import {readFileSync,readdirSync} from "node:fs";
import {join,resolve,sep} from "node:path";
import {RULES} from "./rules.mjs";
const root=join(process.cwd(),"scripts","critical-excellence");
const base=join(root,"hunters");
const registry=JSON.parse(readFileSync(join(base,"registry.json"),"utf8"));
const errors=[];
if(!Array.isArray(registry.hunters)||registry.hunters.length===0){console.error("Registry must contain at least one hunter.");process.exit(1)}
const ids=new Set(RULES.map(function(rule){return rule[0]}));
const names=registry.hunters.map(function(h){return h.name});
if(new Set(names).size!==names.length)errors.push("Duplicate hunter names in registry");
const registered=new Set(names);
for(const h of registry.hunters){
 if(!h||typeof h.name!=="string"||!/^[a-z0-9-]+$/.test(h.name)){errors.push("Invalid hunter name in registry");continue}
 const file=join(base,h.name,"hunter.json");
 try{
  const mod=JSON.parse(readFileSync(file,"utf8"));
  if(mod.name!==h.name)errors.push(h.name+": module name mismatch");
  if(!mod.contract||!mod.contract.endsWith("finding.schema.json"))errors.push(h.name+": finding schema contract missing");
  const schemaPath=resolve(join(base,h.name),mod.contract);
  if(schemaPath!==resolve(root,"finding.schema.json"))errors.push(h.name+": schema contract resolves outside canonical finding schema");
  if(!Array.isArray(mod.rule_ids))errors.push(h.name+": rule_ids must be an array");
  for(const id of mod.rule_ids||[])if(!ids.has(id))errors.push(h.name+": unknown rule ID "+id);
 }catch(e){errors.push(h.name+": hunter module missing or invalid JSON ("+e.message+")")}
}
for(const dir of readdirSync(base,{withFileTypes:true}).filter(function(x){return x.isDirectory()}).map(function(x){return x.name}))if(!registered.has(dir))errors.push(dir+": module not registered");
if(errors.length){console.error(errors.join("\n"));process.exit(1)}
console.log("Hunter registry valid: "+registry.hunters.length+" modules, "+RULES.length+" rules.");
