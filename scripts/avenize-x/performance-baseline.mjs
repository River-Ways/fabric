#!/usr/bin/env node
import {chromium as playwrightChromium} from "@playwright/test";
import {createRequire} from "node:module";
import {execFileSync} from "node:child_process";
import {platform} from "node:os";
import {mkdir, writeFile} from "node:fs/promises";
import {isSuccessfulNavigation, summarizeSuccessfulMeasurements, paintMetric} from "./performance-metrics.mjs";
import {installMainFrameNavigationBoundary} from "./performance-navigation-boundary.mjs";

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
  const chromiumModule = serverlessRequire("@sparticuz/chromium");
  // Node's require(ESM) returns a module namespace; the package's Chromium
  // class (and its static args/executablePath API) is the default export.
  const serverlessChromium = chromiumModule.default ?? chromiumModule;
  if (!Array.isArray(serverlessChromium.args)) {
    throw new Error("@sparticuz/chromium did not expose its default Chromium args array.");
  }
  browser = await playwrightChromium.launch({
    args: [...serverlessChromium.args, "--disable-gpu"],
    executablePath: await serverlessChromium.executablePath(),
    headless: true
  });
} else {
  browser = await playwrightChromium.launch({headless:true});
}
const raw = [];
let pageErrors = 0;
let failedNavigations = 0;
// The serverless Chromium headless shell can be unstable when creating many
// isolated BrowserContexts. Create one dedicated context and reuse it, clearing
// cookies, cache and origin storage before each read-only navigation sample.
const serverlessContext = browserRuntime === "sparticuz"
  ? await browser.newContext({
      viewport, deviceScaleFactor: profile === "mobile-emulated" ? 2 : 1,
      isMobile: profile === "mobile-emulated", hasTouch: profile === "mobile-emulated",
      reducedMotion: "reduce", colorScheme: "light"
    })
  : null;
const serverlessPage = serverlessContext ? await serverlessContext.newPage() : null;
const installNavigationBoundary = page => installMainFrameNavigationBoundary(page, base.origin);
if (serverlessPage) await installNavigationBoundary(serverlessPage);
if (serverlessPage) {
  serverlessPage.on("pageerror", () => { pageErrors++; });
  await serverlessPage.addInitScript(() => {
    window.__avenize_lcp = null;
    try {
      new PerformanceObserver(list => {
        const entries = list.getEntries();
        if (entries.length) window.__avenize_lcp = entries[entries.length - 1].startTime;
      }).observe({type:"largest-contentful-paint", buffered:true});
    } catch {}
  });
}
try {
  for (const target of targets) {
    for (let sample = 0; sample < count; sample++) {
      let context;
      let page;
      if (serverlessPage) {
        page = serverlessPage;
        context = serverlessContext;
        await page.goto("about:blank").catch(() => {});
        await context.clearCookies();
        const cdp = await context.newCDPSession(page);
        try {
          await cdp.send("Network.clearBrowserCache");
          await cdp.send("Network.clearBrowserCookies");
          await cdp.send("Storage.clearDataForOrigin", {origin:base.origin,storageTypes:"all"});
          await cdp.send("Emulation.setDeviceMetricsOverride", {
            width:viewport.width,height:viewport.height,
            deviceScaleFactor:profile === "mobile-emulated" ? 2 : 1,
            mobile:profile === "mobile-emulated"
          });
          await cdp.send("Emulation.setTouchEmulationEnabled", {
            enabled:profile === "mobile-emulated"
          });
          await cdp.send("Emulation.setEmulatedMedia", {
            features:[
              {name:"prefers-reduced-motion",value:"reduce"},
              {name:"prefers-color-scheme",value:"light"}
            ]
          });
        } finally {
          await cdp.detach();
        }
      } else {
        context = await browser.newContext({
          viewport, deviceScaleFactor: profile === "mobile-emulated" ? 2 : 1,
          isMobile: profile === "mobile-emulated", hasTouch: profile === "mobile-emulated",
          reducedMotion: "reduce", colorScheme: "light"
        });
        page = await context.newPage();
        await installNavigationBoundary(page);
        page.on("pageerror", () => { pageErrors++; });
        await page.addInitScript(() => {
          window.__avenize_fcp = null;
          window.__avenize_lcp = null;
          try {
            new PerformanceObserver(list => {
              for (const entry of list.getEntries()) {
                if (entry.name === "first-contentful-paint") window.__avenize_fcp = entry.startTime;
              }
            }).observe({type:"paint", buffered:true});
          } catch {}
          try {
            new PerformanceObserver(list => {
              const entries = list.getEntries().filter(entry => !entry.hadRecentInput);
              if (entries.length) window.__avenize_lcp = entries[entries.length - 1].startTime;
            }).observe({type:"largest-contentful-paint", buffered:true});
          } catch {}
        });
      }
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
          const paints = performance.getEntriesByType("paint");
          const value = n => Number.isFinite(n) && n >= 0 ? Number(n.toFixed(2)) : null;
          return {
            ttfb_ms: nav ? value(nav.responseStart - nav.requestStart) : null,
            dom_content_loaded_ms: nav ? value(nav.domContentLoadedEventEnd) : null,
            load_event_ms: nav ? value(nav.loadEventEnd) : null,
            paint_entries: paints.map(entry => ({name:entry.name,startTime:entry.startTime})),
            fcp_observed_ms: window.__avenize_fcp,
            lcp_observed_ms: window.__avenize_lcp,
            transfer_bytes: nav ? nav.transferSize : null
          };
        });
        const normalizePaint = value => Number.isFinite(value) && value >= 0 ? Number(value.toFixed(2)) : null;
        metrics.fcp_ms = normalizePaint(paintMetric(metrics.paint_entries, "first-contentful-paint", metrics.fcp_observed_ms));
        metrics.lcp_ms = normalizePaint(paintMetric(metrics.paint_entries, "largest-contentful-paint", metrics.lcp_observed_ms));
        delete metrics.paint_entries;
        delete metrics.fcp_observed_ms;
        delete metrics.lcp_observed_ms;
      } catch (e) {
        navigationFailed = true;
        error = e?.name || "navigation_error";
      }
      if (navigationFailed) failedNavigations++;
      raw.push({path:target.pathname,sample,status,wall_navigation_ms:Number((performance.now()-started).toFixed(2)),...metrics,error});
      if (!serverlessPage) await context.close();
    }
  }
} finally {
  await browser.close();
}
const metricsKeys=["wall_navigation_ms","ttfb_ms","dom_content_loaded_ms","load_event_ms","fcp_ms","lcp_ms"];
const routes=targets.map(target=>{
  const rows=raw.filter(row=>row.path===target.pathname);
  const successes=rows.filter(row=>isSuccessfulNavigation(row.status,row.error)).length;
  return {path:target.pathname,successes,failures:rows.length-successes,metrics:Object.fromEntries(metricsKeys.map(key=>[key,summarizeSuccessfulMeasurements(rows,key)]))};
});
const report={
  schema:"avenize-x-performance-baseline/v1",measured_at:new Date().toISOString(),commit:git(["rev-parse","HEAD"]),tree:git(["rev-parse","HEAD^{tree}"]),
  method:browserRuntime === "sparticuz"
    ? "single isolated serverless browser context reused with cookies/cache/origin storage cleared before each sample; full-document navigation; read-only GET; timing captured from Navigation Timing/Paint Timing/Largest Contentful Paint and Playwright wall clock"
    : "fresh browser context per sample; full-document navigation; read-only GET; timing captured from Navigation Timing/Paint Timing/Largest Contentful Paint and Playwright wall clock",
  environment:{platform:platform(),browser:"Chromium via Playwright",browser_runtime:browserRuntime,browser_context_mode:serverlessPage?"single-context-reset-per-sample":"fresh-context-per-sample",profile,viewport,device_scale_factor:profile==="mobile-emulated"?2:1,reduced_motion:"reduce",network:"host default; no throttling",cpu_throttling:"none",physical_device:false,authenticated:false},
  samples_per_route:count,page_errors:pageErrors,failed_navigations:failedNavigations,routes,raw_samples:raw,
  limitations:["This is one execution environment, not a global percentile.","Mobile profile is emulated; it is not a physical low-end device.","No network/CPU throttling is applied unless a future controlled runner adds it.","SPA interaction latency and authenticated business-data freshness are not measured by this navigation harness.",...(serverlessPage?["Serverless Chromium reuses one dedicated browser context because its headless runtime can be unstable when creating many isolated contexts; cookies, cache and origin storage are cleared between samples."]:[])]
};
const outputName = process.env.PERF_OUTPUT_NAME || "baseline.json";
if (!/^[A-Za-z0-9][A-Za-z0-9._-]*\.json$/.test(outputName)) throw new Error("PERF_OUTPUT_NAME must be a safe JSON filename");
await mkdir("artifacts/perf", {recursive:true});
const outputPath = `artifacts/perf/${outputName}`;
await writeFile(outputPath, JSON.stringify(report,null,2)+"\n", {mode:0o600});
console.log(JSON.stringify({output:outputPath,commit:report.commit,tree:report.tree,routes:report.routes,environment:report.environment},null,2));
if (routes.every(route => route.successes === 0)) process.exitCode=1;
