#!/usr/bin/env node
/**
 * Vercel artifact gate. This runs after Vite has built the Preview bundle.
 *
 * It proves that the browser artifact contains one real Supabase project,
 * a publishable/anon key, no placeholder endpoint, and the configured Meta
 * Pixel ID. The separate Meta Pixel unit tests prove consent behavior; this
 * gate proves that the intended build-time configuration actually reached
 * the deployed JavaScript.
 *
 * VERCEL_ASSETS_DIR is an internal test seam. Production/Preview builds use
 * dist/assets by default.
 */
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { bundleProblems, inspectBundle } from "./lib/bundle-env.mjs";

const assetsDir = (process.env.VERCEL_ASSETS_DIR ?? "").trim() || resolve("dist/assets");
const pixelId = (process.env.VITE_META_PIXEL_ID ?? process.env.META_PIXEL_ID ?? "").trim();
const problems = [];
const vercelConfig = JSON.parse(readFileSync(resolve("vercel.json"), "utf8"));
const appShell = readFileSync(resolve("dist/index.html"), "utf8");
const marketingHome = readFileSync(resolve("dist/marketing/index.html"), "utf8");

const headerRules = vercelConfig.headers ?? [];
const globalHeaders = headerRules.find((rule) => rule.source === "/(.*)" && !rule.has)?.headers ?? [];
const headerValue = (name) => globalHeaders.find((header) => header.key.toLowerCase() === name.toLowerCase())?.value ?? "";
const requiredSecurityHeaders = [
  "Strict-Transport-Security", "X-Content-Type-Options", "X-DNS-Prefetch-Control",
  "Origin-Agent-Cluster", "X-Frame-Options", "Referrer-Policy",
  "Cross-Origin-Opener-Policy", "X-Permitted-Cross-Domain-Policies",
  "Permissions-Policy", "Content-Security-Policy", "Cross-Origin-Resource-Policy",
];
for (const name of requiredSecurityHeaders) {
  if (!headerValue(name)) problems.push(`Vercel response-header policy is missing ${name}.`);
}
const csp = headerValue("Content-Security-Policy");
if (!csp.includes("https://connect.facebook.net")) {
  problems.push("Vercel CSP does not allow the Meta Pixel script origin (connect.facebook.net).");
}
if (!csp.includes("https://www.googletagmanager.com")) {
  problems.push("Vercel CSP does not allow the Google Tag Manager script origin.");
}
const appHostHeaders = headerRules.find((rule) => rule.has?.some((condition) => condition.type === "host" && condition.value === "app.avenize.com"))?.headers ?? [];
if (!appHostHeaders.some((header) => header.key === "X-Robots-Tag" && header.value.includes("noindex"))) {
  problems.push("app.avenize.com must send X-Robots-Tag: noindex.");
}
if (!appHostHeaders.some((header) => header.key === "Cache-Control" && header.value.includes("no-store"))) {
  problems.push("app.avenize.com responses must be private and non-cacheable.");
}
const previewHostRule = headerRules.find((rule) => rule.has?.some((condition) => condition.type === "host" && typeof condition.value === "string" && condition.value.includes("vercel")) && rule.headers?.some((header) => header.key === "X-Robots-Tag" && header.value.includes("noindex")));
if (!previewHostRule) {
  problems.push("Vercel Preview hosts must send X-Robots-Tag: noindex.");
}
const rewriteMatches = (source, hostValue, destination) => vercelConfig.rewrites?.some((rule) =>
  rule.source === source &&
  rule.destination === destination &&
  rule.has?.some((condition) => condition.type === "host" && condition.value === hostValue),
);
if (!rewriteMatches("/", "avenize.com", "/marketing/index.html")) {
  problems.push("The apex host must rewrite its root to the static marketing homepage.");
}
if (!rewriteMatches("/(.*)", "app.avenize.com", "/index.html")) {
  problems.push("The app host must route application paths to the SPA shell.");
}
if (!vercelConfig.rewrites?.some((rule) => rule.source === "/" && rule.destination === "/marketing/index.html" && rule.has?.some((condition) => condition.type === "host" && typeof condition.value === "string" && condition.value.includes("vercel")))) {
  problems.push("Vercel Preview root must render the marketing homepage for review.");
}
if (vercelConfig.git?.deploymentEnabled?.main !== false) {
  problems.push("Vercel automatic Production deployment from main must remain disabled.");
}
const redirects = vercelConfig.redirects ?? [];
if (!redirects.some((rule) => rule.source === "/" && rule.destination === "/app" && rule.has?.some((condition) => condition.type === "host" && condition.value === "app.avenize.com"))) {
  problems.push("app.avenize.com root must redirect to /app.");
}
if (!redirects.some((rule) => rule.has?.some((condition) => condition.type === "query" && ["reference", "trxref"].includes(condition.key)) && String(rule.destination).includes("/app/subscription"))) {
  problems.push("Paystack reference/trxref returns must be forwarded to Subscription & Billing.");
}
if (!redirects.some((rule) => rule.source === "/book" && rule.destination === "/contact")) {
  problems.push("The generic /book route must redirect to /contact.");
}
if (!appShell.includes('id="root"') || !/name="robots" content="noindex/i.test(appShell)) {
  problems.push("The Vercel SPA shell must have the application root and a noindex directive.");
}
if (!marketingHome.includes("https://avenize.com/") || !/<h1\b/i.test(marketingHome)) {
  problems.push("The static marketing homepage must have its apex canonical and a primary H1.");
}

if (!/^\d{5,20}$/.test(pixelId)) {
  problems.push("VITE_META_PIXEL_ID is missing or malformed; the Vercel Preview artifact would have no configured Meta Pixel.");
}

const bundle = inspectBundle(assetsDir);
if (!bundle.ok) {
  problems.push(`Could not inspect the Vercel JavaScript artifact (${bundle.reason}).`);
} else {
  problems.push(...bundleProblems(bundle));
  if (bundle.placeholderRefs > 0) {
    problems.push(`The built artifact contains ${bundle.placeholderRefs} placeholder.supabase.co reference(s).`);
  }
  if (pixelId && !bundle.files.some((file) => readFileSync(file, "utf8").includes(pixelId))) {
    problems.push("The configured VITE_META_PIXEL_ID was not found in any built JavaScript asset.");
  }
}

if (problems.length > 0) {
  console.error("Vercel artifact integrity: FAIL");
  for (const problem of problems) console.error(`- ${problem}`);
  process.exitCode = 1;
} else {
  console.log(`Vercel artifact integrity: PASS (${bundle.files.length} JavaScript assets; Supabase and Meta Pixel build configuration verified).`);
}
