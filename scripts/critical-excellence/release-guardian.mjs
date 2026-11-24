#!/usr/bin/env node
import {readFileSync} from "node:fs";
import {join} from "node:path";
const file=join(process.cwd(),"reports","critical-excellence","latest.json");
let report;
try{report=JSON.parse(readFileSync(file,"utf8"))}catch{console.error("BLOCKED: Critical Excellence report missing or invalid. Run npm run excellence:scan first.");process.exit(2)}
const required=["schema_version","generated_at","commit","files_scanned","findings_total","counts","findings"];
const missing=required.filter(k=>!(k in report));
if(missing.length){console.error("BLOCKED: report missing fields: "+missing.join(", "));process.exit(2)}
const invalid=report.findings.filter(f=>!f.id||!f.hunter||!f.path||!Number.isInteger(f.line)||!f.status);
const high=report.findings.filter(f=>["CRITICAL","HIGH"].includes(f.severity)&&!["verified-fixed","accepted-risk","false-positive"].includes(f.status));
console.log("Critical Excellence release screening");
console.log("Commit: "+report.commit);
console.log("Findings: "+report.findings_total);
console.log("Critical: "+(report.counts.CRITICAL??0)+" | High: "+(report.counts.HIGH??0));
console.log("Invalid finding records: "+invalid.length);
console.log("Unresolved Critical/High findings: "+high.length);
if(invalid.length||high.length){console.error("BLOCKED: unresolved high-risk or invalid findings require triage and independent verification.");process.exitCode=1}
else console.log("SCREENING CLEAR — this is not release certification or deployment approval.");
