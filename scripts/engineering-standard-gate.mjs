import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { resolve } from "node:path";

export const REQUIRED_DISCIPLINES = [
  "systems",
  "requirements",
  "reliability",
  "verification-validation",
  "release",
  "operations",
  "security",
  "performance",
  "configuration-change",
  "risk",
  "evidence",
];

const REQUIRED_APPROVALS = [
  "production-cutover",
  "production-promotion",
  "production-migration",
  "destructive-data-operation",
  "customer-data-mutation",
  "live-payment-or-refund",
  "secret-disclosure-or-permission-expansion",
  "paid-plan-or-recurring-cost",
  "disable-production-fallback",
];

const REQUIRED_GUARDRAILS = [
  "blocked-is-not-pass",
  "historical-pass-is-not-current-pass",
  "same-sha-for-release-gates",
  "no-production-action-without-approval",
  "reuse-existing-controls-before-adding-new-ones",
  "policy-gate-does-not-certify-product-readiness",
];

const REQUIRED_EXECUTION_CYCLE = ["MOUSE", "MAIZE", "CHEESE"];
const REQUIRED_WORK_ITEM_SEQUENCE = ["CHEESE", "MOUSE", "SHORTEST PATH", "MAIZE", "PROVE", "INTEGRATE", "CERTIFY", "LEARN"];

const REQUIRED_LIFECYCLE = [
  "NOT STARTED",
  "IN PROGRESS",
  "IMPLEMENTED",
  "VERIFIED",
  "INTEGRATED",
  "RELEASED",
  "CERTIFIED",
];

const REQUIRED_EVIDENCE_FIELDS = [
  "requirementId",
  "evidenceType",
  "environment",
  "observation",
  "result",
  "timestamp",
  "artifact",
  "limitations",
  "reviewer",
];

const ALLOWED_EVIDENCE_TYPES = [
  "SOURCE",
  "AUTOMATED TEST",
  "CI EXACT-SHA",
  "PREVIEW",
  "PRODUCTION",
  "HUMAN / CUSTOMER",
  "LEGAL REVIEW",
];

const ALLOWED_RESULTS = ["PASS", "FAIL", "BLOCKED", "NOT RUN"];

function addMissing(errors, values, required, label) {
  const actual = new Set(values);
  for (const value of required) {
    if (!actual.has(value)) errors.push(`${label} is missing required value: ${value}`);
  }
}

export function validateContract(contract, standardDoc, workItemTemplate, packageJson, ciWorkflow, agentInstructions) {
  const errors = [];
  if (!contract || typeof contract !== "object" || Array.isArray(contract)) {
    return ["Contract must be a JSON object"];
  }

  if (contract.standardId !== "ACES-001") errors.push("standardId must be ACES-001");
  if (contract.governingBlueprint !== "AMDCB-001") errors.push("governingBlueprint must be AMDCB-001");
  if (contract.orchestration !== "ACE-001") errors.push("orchestration must be ACE-001");

  const disciplines = Array.isArray(contract.disciplines) ? contract.disciplines : [];
  const disciplineIds = disciplines.map((item) => item?.id).filter(Boolean);
  if (new Set(disciplineIds).size !== disciplineIds.length) errors.push("discipline IDs must be unique");
  addMissing(errors, disciplineIds, REQUIRED_DISCIPLINES, "disciplines");

  for (const discipline of disciplines) {
    if (!discipline?.name?.trim()) errors.push(`discipline ${discipline?.id ?? "(unknown)"} needs a name`);
    if (!discipline?.mandate?.trim()) errors.push(`discipline ${discipline?.id ?? "(unknown)"} needs a mandate`);
    if (!Array.isArray(discipline?.controls) || discipline.controls.length < 2) {
      errors.push(`discipline ${discipline?.id ?? "(unknown)"} needs at least two controls`);
    }
  }

  const lifecycle = Array.isArray(contract.lifecycle) ? contract.lifecycle : [];
  if (new Set(lifecycle).size !== lifecycle.length) errors.push("lifecycle states must be unique");
  if (JSON.stringify(lifecycle) !== JSON.stringify(REQUIRED_LIFECYCLE)) {
    errors.push("lifecycle must preserve the canonical ordered states");
  }

  addMissing(errors, contract.approvals ?? [], REQUIRED_APPROVALS, "approval boundaries");
  addMissing(errors, contract.guardrails ?? [], REQUIRED_GUARDRAILS, "guardrails");

  const evidence = contract.evidence ?? {};
  addMissing(errors, evidence.types ?? [], ALLOWED_EVIDENCE_TYPES, "evidence types");
  addMissing(errors, evidence.results ?? [], ALLOWED_RESULTS, "evidence results");
  addMissing(errors, evidence.requiredFields ?? [], REQUIRED_EVIDENCE_FIELDS, "evidence fields");
  addMissing(errors, evidence.shaRequiredFor ?? [], ["CI EXACT-SHA", "PREVIEW"], "SHA-required evidence classes");

  if (JSON.stringify(contract.executionCycle) !== JSON.stringify(REQUIRED_EXECUTION_CYCLE)) {
    errors.push("executionCycle must preserve Mouse → Maize → Cheese order");
  }
  if (JSON.stringify(contract.workItemSequence) !== JSON.stringify(REQUIRED_WORK_ITEM_SEQUENCE)) {
    errors.push("workItemSequence must preserve the canonical outcome-to-certification order");
  }

  if (typeof standardDoc !== "string" || standardDoc.trim().length < 500) {
    errors.push("engineering standard document is missing or unexpectedly short");
  } else {
    for (const heading of [
      "## 1. Purpose",
      "## 2. Authority and relationship",
      "## 3. Integrated disciplines",
      "## 4. Required work-item contract",
      "## 6. Verification and evidence contract",
      "## 7. Risk and approval boundaries",
      "## 8. Release and operations contract",
      "## 11. Adoption and enforcement",
    ]) {
      if (!standardDoc.includes(heading)) errors.push(`engineering standard is missing section: ${heading}`);
    }
  }

  if (typeof workItemTemplate !== "string" || workItemTemplate.trim().length < 300) {
    errors.push("engineering work-item template is missing or unexpectedly short");
  } else {
    for (const marker of ["CHEESE", "MOUSE", "MAIZE", "PROVE", "INTEGRATE", "RELEASE", "OPERATE", "CERTIFY"]) {
      if (!workItemTemplate.includes(marker)) errors.push(`work-item template is missing required marker: ${marker}`);
    }
  }

  if (packageJson?.scripts?.["avenize:engineering:standard"] !== "node scripts/engineering-standard-gate.mjs") {
    errors.push("package.json must expose the ACES policy gate script");
  }
  if (packageJson?.scripts?.["test:engineering:standard"] !== "node scripts/test-engineering-standard-gate.mjs") {
    errors.push("package.json must expose the ACES policy test script");
  }
  if (typeof agentInstructions !== "string" ||
      !agentInstructions.includes("Mandatory engineering standard — ACES-001") ||
      !agentInstructions.includes("ENGINEERING_WORK_ITEM_TEMPLATE.md") ||
      !agentInstructions.includes("AMDCB-001")) {
    errors.push("AGENTS.md must make ACES-001 and the work-item template mandatory");
  }
  if (typeof ciWorkflow !== "string" || !ciWorkflow.includes("engineering-standard:") ||
      !ciWorkflow.includes("run: npm run test:engineering:standard") ||
      !ciWorkflow.includes("run: npm run avenize:engineering:standard") ||
      !ciWorkflow.includes("ux-tests, engineering-standard]")) {
    errors.push("CI must run ACES tests and policy gate, and require the job before build");
  }

  return errors;
}

export function validateEvidenceRecord(record) {
  const errors = [];
  if (!record || typeof record !== "object" || Array.isArray(record)) {
    return ["Evidence record must be an object"];
  }

  for (const field of REQUIRED_EVIDENCE_FIELDS) {
    if (typeof record[field] !== "string" || !record[field].trim()) {
      errors.push(`Evidence record requires non-empty ${field}`);
    }
  }

  if (record.evidenceType && !ALLOWED_EVIDENCE_TYPES.includes(record.evidenceType)) {
    errors.push(`Unsupported evidenceType: ${record.evidenceType}`);
  }
  if (record.result && !ALLOWED_RESULTS.includes(record.result)) {
    errors.push(`Unsupported result: ${record.result}`);
  }
  if (record.timestamp && Number.isNaN(Date.parse(record.timestamp))) {
    errors.push("timestamp must be parseable as an ISO-compatible date/time");
  }
  if (["CI EXACT-SHA", "PREVIEW"].includes(record.evidenceType)) {
    if (!/^[a-f0-9]{40}$/i.test(record.repositorySha ?? "")) {
      errors.push(`${record.evidenceType} evidence requires a full 40-character repositorySha`);
    }
  }
  return errors;
}

export function isAllowedTransition(current, next) {
  const from = REQUIRED_LIFECYCLE.indexOf(current);
  const to = REQUIRED_LIFECYCLE.indexOf(next);
  return from >= 0 && to === from + 1;
}

export function runEngineeringStandardGate(root = process.cwd()) {
  const contract = JSON.parse(readFileSync(`${root}/docs/engineering/engineering-standard.contract.json`, "utf8"));
  const standardDoc = readFileSync(`${root}/docs/engineering/AVENIZE_COMPLETE_ENGINEERING_STANDARD.md`, "utf8");
  const workItemTemplate = readFileSync(`${root}/docs/engineering/ENGINEERING_WORK_ITEM_TEMPLATE.md`, "utf8");
  const packageJson = JSON.parse(readFileSync(`${root}/package.json`, "utf8"));
  const ciWorkflow = readFileSync(`${root}/.github/workflows/ci.yml`, "utf8");
  const agentInstructions = readFileSync(`${root}/AGENTS.md`, "utf8");
  return validateContract(contract, standardDoc, workItemTemplate, packageJson, ciWorkflow, agentInstructions);
}

if (process.argv[1] && fileURLToPath(import.meta.url) === resolve(process.argv[1])) {
  const errors = runEngineeringStandardGate();
  if (errors.length) {
    console.error("ACES-001 policy integrity: FAIL");
    for (const error of errors) console.error(`- ${error}`);
    process.exitCode = 1;
  } else {
    console.log("ACES-001 policy integrity: PASS");
    console.log(`Validated ${REQUIRED_DISCIPLINES.length} disciplines, lifecycle, evidence vocabulary, approvals and guardrails.`);
    console.log("This result validates the engineering policy contract only; it is not product or production certification.");
  }
}
