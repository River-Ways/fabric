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
