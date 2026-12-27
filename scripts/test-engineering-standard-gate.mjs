import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import {
  isAllowedTransition,
  validateContract,
  validateEvidenceRecord,
} from "./engineering-standard-gate.mjs";

const contract = JSON.parse(readFileSync("docs/engineering/engineering-standard.contract.json", "utf8"));
const standard = readFileSync("docs/engineering/AVENIZE_COMPLETE_ENGINEERING_STANDARD.md", "utf8");
const workItemTemplate = readFileSync("docs/engineering/ENGINEERING_WORK_ITEM_TEMPLATE.md", "utf8");
const packageJson = JSON.parse(readFileSync("package.json", "utf8"));
const ciWorkflow = readFileSync(".github/workflows/ci.yml", "utf8");
const agentInstructions = readFileSync("AGENTS.md", "utf8");
const validate = (value, template = workItemTemplate, pkg = packageJson, workflow = ciWorkflow, agents = agentInstructions) =>
  validateContract(value, standard, template, pkg, workflow, agents);

assert.deepEqual(validate(contract), [], "the checked-in ACES contract should be valid");

const duplicateDiscipline = structuredClone(contract);
duplicateDiscipline.disciplines.push(structuredClone(duplicateDiscipline.disciplines[0]));
assert.ok(validate(duplicateDiscipline).some((error) => error.includes("unique")));

const missingDiscipline = structuredClone(contract);
missingDiscipline.disciplines = missingDiscipline.disciplines.filter((item) => item.id !== "security");
assert.ok(validate(missingDiscipline).some((error) => error.includes("security")));

const reorderedLifecycle = structuredClone(contract);
reorderedLifecycle.lifecycle.reverse();
assert.ok(validate(reorderedLifecycle).some((error) => error.includes("canonical ordered")));

const reorderedExecution = structuredClone(contract);
reorderedExecution.executionCycle.reverse();
assert.ok(validate(reorderedExecution).some((error) => error.includes("Mouse → Maize → Cheese")));

assert.ok(validate(contract, "", packageJson, ciWorkflow).some((error) => error.includes("work-item template")));
assert.ok(validate(contract, workItemTemplate, packageJson, ciWorkflow.replace("engineering-standard:", "engineering-standard-disabled:")).some((error) => error.includes("CI must run ACES")));
assert.ok(validate(contract, workItemTemplate, packageJson, ciWorkflow, "").some((error) => error.includes("AGENTS.md must make ACES-001")));

const validEvidence = {
  requirementId: "D-02",
  evidenceType: "CI EXACT-SHA",
  environment: "GitHub Actions",
  observation: "Required checks completed on the candidate commit",
  result: "PASS",
  timestamp: "2026-12-27T12:00:00Z",
  artifact: "https://example.invalid/workflow/123",
  limitations: "Does not prove production behavior",
  reviewer: "Independent reviewer",
  repositorySha: "a".repeat(40),
};
assert.deepEqual(validateEvidenceRecord(validEvidence), []);

const missingSha = { ...validEvidence, repositorySha: "abc" };
assert.ok(validateEvidenceRecord(missingSha).some((error) => error.includes("40-character")));

const blockedEvidence = { ...validEvidence, result: "BLOCKED" };
assert.deepEqual(validateEvidenceRecord(blockedEvidence), [], "BLOCKED is a valid recorded result, not a pass");

const invalidResult = { ...validEvidence, result: "SUCCESS" };
assert.ok(validateEvidenceRecord(invalidResult).some((error) => error.includes("Unsupported result")));

assert.equal(isAllowedTransition("NOT STARTED", "IN PROGRESS"), true);
assert.equal(isAllowedTransition("IMPLEMENTED", "VERIFIED"), true);
assert.equal(isAllowedTransition("NOT STARTED", "VERIFIED"), false);
assert.equal(isAllowedTransition("CERTIFIED", "RELEASED"), false);
assert.equal(isAllowedTransition("UNKNOWN", "IN PROGRESS"), false);

import { spawnSync } from "node:child_process";
const cli = spawnSync(process.execPath, ["scripts/engineering-standard-gate.mjs"], { encoding: "utf8" });
assert.equal(cli.status, 0, `policy CLI should exit 0; stderr: ${cli.stderr}`);
assert.match(cli.stdout, /ACES-001 policy integrity: PASS/);

console.log("ACES-001 policy tests: PASS (19 assertions)");
