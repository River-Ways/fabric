import {readFileSync,readdirSync} from "node:fs";
import {join} from "node:path";
import {RULES} from "./rules.mjs";
const base=join(process.cwd(),"scripts","critical-excellence","hunters");
const registry=JSON.parse(readFileSync(join(base,"registry.json"),"utf8"));
const errors=[];
const ids=new Set(RULES.map(r=>r[0]));
const registered=new Set(registry.hunters.map(h=>h.name));
for(const h of registry.hunters){
 const file=join(base,h.name,"hunter.json");
 try{
  const mod=JSON.parse(readFileSync(file,"utf8"));
  if(mod.name!==h.name)errors.push(\`${h.name}: module name mismatch\`);
  if(!mod.contract||!mod.contract.endsWith("finding.schema.json"))errors.push(\`${h.name}: finding schema contract missing\`);
  for(const id of mod.rule_ids??[])if(!ids.has(id))errors.push(\`${h.name}: unknown rule ID ${id}\`);
 }catch{errors.push(\`${h.name}: hunter module missing or invalid JSON\`)}
}
for(const dir of readdirSync(base,{withFileTypes:true}).filter(x=>x.isDirectory()).map(x=>x.name))if(!registered.has(dir))errors.push(\`${dir}: module not registered\`);
if(errors.length){console.error(errors.join("\\n"));process.exit(1)}
console.log(\`Hunter registry valid: ${registry.hunters.length} modules, ${RULES.length} rules.\`);
