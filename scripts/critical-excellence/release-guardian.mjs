#!/usr/bin/env node
import {readFileSync} from "node:fs";
import {join} from "node:path";
const file=join(process.cwd(),"reports","critical-excellence","latest.json");
let report;
try{report=JSON.parse(readFileSync(file,"utf8"))}catch{console.error("BLOCKED: Critical Excellence report missing or invalid. Run npm run excellence:scan first.");process.exit(2)}
const required=["schema_version","generated_at","commit","files_scanned","findings_total","counts","findings"];
const missing=required.filter(k=>!(k in report));
if(missing.length){console.error("BLOCKED: report missing fields: "+missing.join(", "));process.exit(2)}
const errors=[];
if(typeof report.commit!=="string"||!report.commit.trim())errors.push("commit must be a non-empty string");
if(!Number.isInteger(report.files_scanned)||report.files_scanned<0)errors.push("files_scanned must be a non-negative integer");
if(!Array.isArray(report.findings))errors.push("findings must be an array");
if(!report.counts||typeof report.counts!=="object"||Array.isArray(report.counts))errors.push("counts must be an object");
if(!errors.length){
 if(report.findings_total!==report.findings.length)errors.push("findings_total does not match findings array");
 const allowedSeverity=["CRITICAL","HIGH","MEDIUM","LOW","INFO"];
 const allowedStatus=["needs-triage","confirmed","false-positive","accepted-risk","in-remediation","fixed-pending-verification","verified-fixed","reopened"];
 for(const [i,f] of report.findings.entries()){
  if(!f||typeof f!=="object"){errors.push("finding "+i+" is not an object");continue}
  for(const k of ["id","hunter","category","title","path","evidence","rationale","status"])if(typeof f[k]!=="string"||!f[k].trim())errors.push("finding "+i+": "+k+" must be a non-empty string");
  if(!/^[A-Z0-9]+-[A-Z0-9-]+$/.test(f.id??""))errors.push("finding "+i+": invalid rule ID");
  if(!allowedSeverity.includes(f.severity))errors.push("finding "+i+": invalid severity");
  if(!allowedStatus.includes(f.status))errors.push("finding "+i+": invalid status");
  if(!["low","medium","high"].includes(f.confidence))errors.push("finding "+i+": invalid confidence");
  if(["accepted-risk","false-positive"].includes(f.status)){
   if(typeof f.reviewer!=="string"||!f.reviewer.trim())errors.push("finding "+i+": "+f.status+" requires reviewer evidence");
   if(typeof f.verification!=="string"||!f.verification.trim())errors.push("finding "+i+": "+f.status+" requires verification evidence");
  }
  if(f.status==="verified-fixed"){
   if(typeof f.fixed_by_commit!=="string"||!f.fixed_by_commit.trim())errors.push("finding "+i+": verified-fixed requires fixed_by_commit");
   if(typeof f.reviewer!=="string"||!f.reviewer.trim())errors.push("finding "+i+": verified-fixed requires reviewer evidence");
   if(typeof f.verification!=="string"||!f.verification.trim())errors.push("finding "+i+": verified-fixed requires verification evidence");
  }
  if(!Number.isInteger(f.line)||f.line<1)errors.push("finding "+i+": line must be a positive integer");
  if(typeof f.evidence==="string"&&f.evidence.length>220)errors.push("finding "+i+": evidence exceeds 220 characters");
 }
 for(const s of allowedSeverity){const actual=report.findings.filter(f=>f?.severity===s).length;if(report.counts[s]!==actual)errors.push("counts."+s+" does not match findings")}
}
if(errors.length){console.error("BLOCKED: invalid report contract");for(const e of errors)console.error("- "+e);process.exit(2)}
const high=report.findings.filter(f=>["CRITICAL","HIGH"].includes(f.severity)&&!["verified-fixed","accepted-risk","false-positive"].includes(f.status));
console.log("Critical Excellence release screening");
console.log("Commit: "+report.commit);
console.log("Findings: "+report.findings_total);
console.log("Critical: "+(report.counts.CRITICAL??0)+" | High: "+(report.counts.HIGH??0));
console.log("Invalid report records: 0");
console.log("Unresolved Critical/High findings: "+high.length);
if(high.length){console.error("BLOCKED: unresolved high-risk findings require triage and independent verification.");process.exitCode=1}
else console.log("SCREENING CLEAR — this is not release certification or deployment approval.");
