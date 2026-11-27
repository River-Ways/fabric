#!/usr/bin/env node
import {chromium as playwrightChromium} from "@playwright/test";
import {createRequire} from "node:module";
import {execFileSync} from "node:child_process";
import {platform} from "node:os";
import {summarize, isSuccessfulNavigation} from "./performance-metrics.mjs";

const base = new URL(process.env.PERF_BASE_URL || "https://avenize.com");
if (base.username || base.password || (base.protocol !== "https:" && !["localhost","127.0.0.1"].includes(base.hostname))) {
  throw new Error("PERF_BASE_URL must be HTTPS (or localhost) and contain no credentials");
}
const count = Math.max(1, Math.min(30, Number.parseInt(process.env.PERF_SAMPLES || "5", 10) || 5));
const profile = process.env.PERF_PROFILE === "mobile-emulated" ? "mobile-emulated" : "desktop";
const viewport = profile === "mobile-emulated" ? {width:390,height:844} : {width:1365,height:768};
const paths = (process.env.PERF_PATHS || "/,/pricing,/login").split(",").map(value => value.trim()).filter(Boolean);
const targets = paths.map(path => {
  if (!path.startsWith("/") || path.startsWith("//") || path.includes("..")) throw new Error("PERF_PATHS accepts safe same-origin absolute paths only");
  const target = new URL(path, base);
  if (target.origin !== base.origin) throw new Error("Performance paths must remain same-origin");
  target.search = "";
  target.hash = "";
  return target;
});
const git = args => { try { return execFileSync("git", args, {encoding:"utf8"}).trim(); } catch { return "unavailable"; } };
const browserRuntime = process.env.AVENIZE_PERF_BROWSER === "sparticuz" ? "sparticuz" : "playwright";
let browser;
if (browserRuntime === "sparticuz") {
  const chromiumRoot = process.env.AVENIZE_CHROMIUM_ROOT;
  if (!chromiumRoot) throw new Error("AVENIZE_CHROMIUM_ROOT is required for the serverless Chromium runtime.");
  const serverlessRequire = createRequire(`${chromiumRoot}/package.json`);
  const serverlessChromium = serverlessRequire("@sparticuz/chromium");
  serverlessChromium.setGraphicsMode = false;
  browser = await playwrightChromium.launch({
    args: serverlessChromium.args,
    executablePath: await serverlessChromium.executablePath(),
    headless: true
  });
} else {
  browser = await playwrightChromium.launch({headless:true});
}
const raw = [];
let pageErrors = 0;
let failedNavigations = 0;
try {
  for (const target of targets) {
    for (let sample = 0; sample < count; sample++) {
      const context = await browser.newContext({
        viewport, deviceScaleFactor: profile === "mobile-emulated" ? 2 : 1,
        isMobile: profile === "mobile-emulated", hasTouch: profile === "mobile-emulated",
        reducedMotion: "reduce", colorScheme: "light"
      });
      const page = await context.newPage();
      page.on("pageerror", () => { pageErrors++; });
      await page.addInitScript(() => {
        window.__avenize_lcp = null;
        try {
          new PerformanceObserver(list => {
            const entries = list.getEntries();
            if (entries.length) window.__avenize_lcp = entries[entries.length - 1].startTime;
          }).observe({type:"largest-contentful-paint", buffered:true});
        } catch {}
      });
      const started = performance.now();
      let status = null, error = null, metrics = {}, navigationFailed = false;
      try {
        const response = await page.goto(target.href, {waitUntil:"domcontentloaded", timeout:45000});
        status = response?.status() ?? null;
        navigationFailed = !isSuccessfulNavigation(status);
        await page.waitForLoadState("load", {timeout:15000}).catch(() => {});
        await page.waitForTimeout(300);
        metrics = await page.evaluate(() => {
          const nav = performance.getEntriesByType("navigation")[0];
          const paint = name => performance.getEntriesByName(name).find(entry => entry.entryType === "paint")?.startTime ?? null;
          const value = n => Number.isFinite(n) && n >= 0 ? Number(n.toFixed(2)) : null;
          return {
            ttfb_ms: nav ? value(nav.responseStart - nav.requestStart) : null,
            dom_content_loaded_ms: nav ? value(nav.domContentLoadedEventEnd) : null,
            load_event_ms: nav ? value(nav.loadEventEnd) : null,
            fcp_ms: value(paint("first-contentful-paint")),
            lcp_ms: value(window.__avenize_lcp),
            transfer_bytes: nav ? nav.transferSize : null
          };
        });
      } catch (e) {
        navigationFailed = true;
        error = e?.name || "navigation_error";
      }
      if (navigationFailed) failedNavigations++;
      raw.push({path:target.pathname,sample,status,wall_navigation_ms:Number((performance.now()-started).toFixed(2)),...metrics,error});
      await context.close();
    }
  }
} finally {
  await browser.close();
}
const metricsKeys=["wall_navigation_ms","ttfb_ms","dom_content_loaded_ms","load_event_ms","fcp_ms","lcp_ms"];
const routes=targets.map(target=>{
  const rows=raw.filter(row=>row.path===target.pathname);
  const successes=rows.filter(row=>isSuccessfulNavigation(row.status,row.error)).length;
  return {path:target.pathname,successes,failures:rows.length-successes,metrics:Object.fromEntries(metricsKeys.map(key=>[key,summarize(rows.map(row=>row[key]))]))};
});
const report={
  schema:"avenize-x-performance-baseline/v1",measured_at:new Date().toISOString(),commit:git(["rev-parse","HEAD"]),tree:git(["rev-parse","HEAD^{tree}"]),
  method:"fresh browser context per sample; full-document navigation; read-only GET; timing captured from Navigation Timing/Paint Timing/Largest Contentful Paint and Playwright wall clock",
  environment:{platform:platform(),browser:"Chromium via Playwright",browser_runtime:browserRuntime,profile,viewport,device_scale_factor:profile==="mobile-emulated"?2:1,reduced_motion:"reduce",network:"host default; no throttling",cpu_throttling:"none",physical_device:false,authenticated:false},
  samples_per_route:count,page_errors:pageErrors,failed_navigations:failedNavigations,routes,raw_samples:raw,
  limitations:["This is one execution environment, not a global percentile.","Mobile profile is emulated; it is not a physical low-end device.","No network/CPU throttling is applied unless a future controlled runner adds it.","SPA interaction latency and authenticated business-data freshness are not measured by this navigation harness."]
};
console.log(JSON.stringify(report,null,2));
if (routes.every(route => route.successes === 0)) process.exitCode=1;
