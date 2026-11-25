import test from "node:test";
import assert from "node:assert/strict";
import {mkdtempSync,mkdirSync,writeFileSync,rmSync,readFileSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {spawnSync} from "node:child_process";
const guardian=join(process.cwd(),"scripts","critical-excellence","release-guardian.mjs");
function run(report){
 const cwd=mkdtempSync(join(tmpdir(),"avenize-guardian-"));
 try{
  const dir=join(cwd,"reports","critical-excellence");mkdirSync(dir,{recursive:true});
  writeFileSync(join(dir,"latest.json"),JSON.stringify(report));
  return spawnSync(process.execPath,[guardian],{cwd,encoding:"utf8"});
 }finally{rmSync(cwd,{recursive:true,force:true})}
}
const base={schema_version:"1.0.0",generated_at:"2026-11-24T00:00:00.000Z",commit:"abc123",files_scanned:10,findings_total:0,counts:{CRITICAL:0,HIGH:0,MEDIUM:0,LOW:0,INFO:0},findings:[]};
const finding={id:"A11Y-IMG-ALT-001",hunter:"accessibility-hunter",severity:"HIGH",category:"accessibility",confidence:"high",title:"Missing image alternative",path:"src/App.tsx",line:4,evidence:"<img src=x>",rationale:"Images need alternatives",status:"needs-triage"};
test("Guardian allows a structurally valid report with no unresolved high findings",()=>{const r=run(base);assert.equal(r.status,0,r.stderr);assert.match(r.stdout,/SCREENING CLEAR/)});
test("Guardian blocks unresolved HIGH findings",()=>{const report={...base,findings_total:1,counts:{...base.counts,HIGH:1},findings:[finding]};const r=run(report);assert.equal(r.status,1);assert.match(r.stderr,/unresolved high-risk/)});
test("Guardian blocks inconsistent report totals and counts",()=>{const report={...base,findings_total:1};const r=run(report);assert.equal(r.status,2);assert.match(r.stderr,/findings_total does not match/)});

test("Guardian rejects accepted-risk without reviewer and verification evidence",()=>{const report={...base,findings_total:1,counts:{...base.counts,HIGH:1},findings:[{...finding,status:"accepted-risk"}]};const r=run(report);assert.equal(r.status,2);assert.match(r.stderr,/accepted-risk requires reviewer evidence/);assert.match(r.stderr,/accepted-risk requires verification evidence/)});
test("Guardian accepts accepted-risk only with recorded reviewer and verification",()=>{const report={...base,findings_total:1,counts:{...base.counts,HIGH:1},findings:[{...finding,status:"accepted-risk",reviewer:"independent-reviewer",verification:"Risk decision approved in security review SR-42"}]};const r=run(report);assert.equal(r.status,0,r.stderr);assert.match(r.stdout,/SCREENING CLEAR/)});
test("Guardian rejects verified-fixed without commit, reviewer and verification evidence",()=>{const report={...base,findings_total:1,counts:{...base.counts,HIGH:1},findings:[{...finding,status:"verified-fixed"}]};const r=run(report);assert.equal(r.status,2);assert.match(r.stderr,/verified-fixed requires fixed_by_commit/);assert.match(r.stderr,/verified-fixed requires reviewer evidence/);assert.match(r.stderr,/verified-fixed requires verification evidence/)});

const findingSchema=JSON.parse(readFileSync(join(process.cwd(),"scripts","critical-excellence","finding.schema.json"),"utf8"));
test("finding schema requires evidence for terminal statuses",()=>{
 assert.deepEqual(findingSchema.allOf[0].if.properties.status.enum,["accepted-risk","false-positive"]);
 assert.deepEqual(findingSchema.allOf[0].then.required,["reviewer","verification"]);
 assert.equal(findingSchema.allOf[1].if.properties.status.const,"verified-fixed");
 assert.deepEqual(findingSchema.allOf[1].then.required,["fixed_by_commit","reviewer","verification"]);
});
