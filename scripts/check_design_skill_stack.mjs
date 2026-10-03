#!/usr/bin/env node
import fs from "node:fs";
import path from "node:path";

const root = process.cwd();
const required = [
  ["skill-stack map", "docs/design/AVENIZE_DESIGN_SKILL_STACK.md"],
  ["design intelligence", ".agents/skills/avenize-design-intelligence/SKILL.md"],
  ["reference registry", "docs/design/AVENIZE_DESIGN_REFERENCE_REGISTRY.md"],
  ["design constitution", "AVENIZE-DESIGN-CONSTITUTION.md"],
  ["brand constitution", "AVENIZE-BRAND-CONSTITUTION.md"],
  ["implementation rules", "DESIGN.md"],
];

const failures = [];
for (const [label, file] of required) {
  const ok = fs.existsSync(path.join(root, file));
  console.log((ok ? "PASS" : "FAIL") + " " + label);
  if (!ok) failures.push(label);
}

const stack = fs.readFileSync(
  path.join(root, "docs/design/AVENIZE_DESIGN_SKILL_STACK.md"),
  "utf8",
);

for (const lens of [
  "Impeccable",
  "UI/UX Pro Max",
  "Emil Kowalski",
  "shadcn/ui",
  "interaction-design",
  "interface-design",
  "web-design-guidelines",
]) {
  const ok = stack.includes(lens);
  console.log((ok ? "PASS" : "FAIL") + " reference lens: " + lens);
  if (!ok) failures.push(lens);
}

for (const rule of [
  "Legacy-zero rule",
  "Mandatory normalization",
  "Browser verification",
  "reduced-motion",
]) {
  const haystack = stack + fs.readFileSync(
    path.join(root, ".agents/skills/avenize-design-intelligence/SKILL.md"),
    "utf8",
  );
  const ok = haystack.toLowerCase().includes(rule.toLowerCase());
  console.log((ok ? "PASS" : "FAIL") + " rule: " + rule);
  if (!ok) failures.push(rule);
}

if (failures.length) {
  console.error("\nAvenize design skill stack gate: FAIL");
  process.exit(1);
}

console.log("\nAvenize design skill stack gate: PASS");
