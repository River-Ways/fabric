#!/usr/bin/env node
/**
 * Avenize anti-slop release gate.
 *
 * Purpose: stop new generic AI/design clichés from entering runtime UI.
 * This is intentionally a small, high-confidence static gate; visual taste
 * still requires browser verification and the Avenize design-skill stack.
 */
import fs from "node:fs";
import path from "node:path";

const root = process.cwd();
const scanRoots = ["src/pages", "src/components", "src/lib", "src/hooks"];
const extensions = new Set([".tsx", ".jsx", ".ts", ".js"]);

const rules = [
  { id: "purple-identity", re: /(?:from|via|to|bg|text|border|ring)-(?:purple|violet)-\d{3,4}\b/gi, message: "purple/violet utility styling is prohibited in runtime UI" },
  { id: "bounce-cliche", re: /\banimate-bounce\b/gi, message: "generic bounce animation is prohibited" },
  { id: "ai-theatre", re: /\b(?:AI-powered|AI powered|AI-first|AI-first)\b/gi, message: "AI-theatre copy is prohibited; lead with the human/business outcome" },
  { id: "marketing-cliche", re: /\b(?:seamless transformation|unleash your potential|the future of AI(?:-powered)? business)\b/gi, message: "generic AI/marketing cliché is prohibited" },
  { id: "synthetic-hype", re: /\b(?:revolutionize|revolutionary|game-changing|game changer|next-generation|cutting-edge)\b/gi, message: "synthetic hype language is prohibited" },
];

function walk(dir) {
  if (!fs.existsSync(dir)) return [];
  const out = [];
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) out.push(...walk(full));
    else if (extensions.has(path.extname(entry.name))) out.push(full);
  }
  return out;
}

const files = scanRoots.flatMap((d) => walk(path.join(root, d)));
const failures = [];

for (const file of files) {
  const source = fs.readFileSync(file, "utf8");
  const lines = source.split(/\r?\n/);
  for (const [index, line] of lines.entries()) {
    if (line.includes("anti-slop-ignore")) continue;
    for (const rule of rules) {
      rule.re.lastIndex = 0;
      if (rule.re.test(line)) {
        failures.push(`${path.relative(root, file)}:${index + 1} [${rule.id}] ${rule.message}`);
      }
    }
  }
}

console.log("=== Avenize Anti-Slop Gate ===");
console.log(`scanned runtime files: ${files.length}`);
console.log(`rules: ${rules.length}`);

if (failures.length) {
  console.error("\nANTI-SLOP VIOLATIONS:");
  for (const failure of failures) console.error(`  ✗ ${failure}`);
  console.error("\nUse Avenize tokens, plain outcome-led language, purposeful motion, and documented exceptions.");
  process.exit(1);
}

console.log("PASS: no prohibited anti-slop patterns detected in runtime UI.");
