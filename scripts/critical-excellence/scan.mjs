#!/usr/bin/env node
import {execFileSync} from "node:child_process";
import {readFileSync,mkdirSync,writeFileSync} from "node:fs";
import {extname,join} from "node:path";
import {createHash} from "node:crypto";
import {RULES,SEVERITIES} from "./rules.mjs";
const root=process.cwd(),strict=process.argv.includes("--strict"),out=join(root,"reports","critical-excellence");
// public/tesseract contains vendored Tesseract.js worker/WASM bundles; dependency integrity is checked separately.
const ignored=/(^|\/)(node_modules|dist|build|coverage|\.git|\.next|\.wrangler|android|ios|vendor|tesseract|reports|critical-excellence)(\/|$)/;
const extensions=new Set([".js",".jsx",".mjs",".cjs",".ts",".tsx",".sql",".py",".sh",".ps1",".yml",".yaml",".json",".html"]);
function files(){try{return execFileSync("git",["ls-files","-co","--exclude-standard"],{encoding:"utf8",maxBuffer:20*1024*1024}).split(/\r?\n/).filter(Boolean).filter(p=>!ignored.test(p)&&extensions.has(extname(p).toLowerCase()))}catch{console.error("Run from a Git working tree.");process.exit(2)}}
function scan(path){let src;try{src=readFileSync(join(root,path),"utf8")}catch{return []}const lines=src.split(/\r?\n/),found=[];for(const [id,hunter,severity,category,confidence,re,title,rationale] of RULES){re.lastIndex=0;let m;while((m=re.exec(src))!==null){const line=src.slice(0,m.index).split("\n").length;const raw=(lines[line-1]??"").trim().slice(0,220);
const evidence=raw.replace(/(?:sk_live_[A-Za-z0-9]{16,}|AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{30,})/g,"[REDACTED_CREDENTIAL]");
const normalized=evidence.replace(/\s+/g," ").trim();
const effectiveSeverity=id==="DB-DESTRUCTIVE-002"&&path.startsWith("tests/")?"MEDIUM":severity;
const fingerprint=createHash("sha256").update([id,path,normalized].join("|")).digest("hex");
const correlation_id=createHash("sha256").update([path,line,normalized].join("|")).digest("hex");
found.push({id,hunter,severity:effectiveSeverity,category,confidence,title,path,line,evidence,rationale,status:"needs-triage",fingerprint,correlation_id});if(!m[0].length)re.lastIndex++}}return found}
const paths=files(),findings=paths.flatMap(scan).sort((a,b)=>SEVERITIES.indexOf(a.severity)-SEVERITIES.indexOf(b.severity)||a.path.localeCompare(b.path)||a.line-b.line);
const counts=Object.fromEntries(SEVERITIES.map(s=>[s,findings.filter(f=>f.severity===s).length]));
const hunters=Object.fromEntries([...new Set(RULES.map(r=>r[1]))].map(h=>[h,findings.filter(f=>f.hunter===h).length]));
const correlations=[...new Set(findings.map(f=>f.correlation_id))].map(id=>({correlation_id:id,observations:findings.filter(f=>f.correlation_id===id).map(f=>({rule_id:f.id,hunter:f.hunter,severity:f.severity,path:f.path,line:f.line})),root_cause_status:"unassessed"}));
const report={schema_version:"1.0.0",generated_at:new Date().toISOString(),repository:(()=>{try{return execFileSync("git",["config","--get","remote.origin.url"],{encoding:"utf8"}).trim()}catch{return "unknown"}})(),commit:(()=>{try{return execFileSync("git",["rev-parse","HEAD"],{encoding:"utf8"}).trim()}catch{return "unknown"}})(),mode:"read-only-static-heuristics",files_scanned:paths.length,findings_total:findings.length,counts,hunter_summary:hunters,findings,correlations,limitations:["Heuristic matches are leads, not proof.","No live service, production database, browser, load or external advisory probe is performed.","A clean scan does not prove absence of defects.","Independent reproduction is required before certification."]};
const md=["# Critical Excellence Report","",`- Generated: ${report.generated_at}`,`- Commit: ${report.commit}`,`- Mode: ${report.mode}`,`- Files scanned: ${report.files_scanned}`,`- Findings: ${report.findings_total}`,"","## Severity","","| Severity | Count |","|---|---:|",...SEVERITIES.map(s=>`| ${s} | ${counts[s]} |`),"","## Hunters","","| Hunter | Count |","|---|---:|",...Object.entries(hunters).map(([h,n])=>`| ${h} | ${n} |`),"","## Findings","",...(findings.length?findings.map((f,i)=>[`### ${i+1}. [${f.severity}] ${f.title}`,`- Hunter: ${f.hunter}`,`- Rule: ${f.id}`,`- Location: ${f.path}:${f.line}`,`- Confidence: ${f.confidence}`,`- Evidence: ${f.evidence.replaceAll("`","'")}`,`- Rationale: ${f.rationale}`,"- Status: Needs triage; not independently reproduced",""].join("\n")):["No matches in current rules."]),"## Limitations",...report.limitations.map(x=>"- "+x),"","## Certification","**NOT CERTIFIED.** Automated screening is not a substitute for targeted tests, independent review or release approval."].join("\n");
mkdirSync(out,{recursive:true});writeFileSync(join(out,"latest.json"),JSON.stringify(report,null,2)+"\n");writeFileSync(join(out,"latest.md"),md+"\n");console.log(md);if(strict&&counts.CRITICAL+counts.HIGH>0)process.exitCode=1;
