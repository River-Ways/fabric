#!/usr/bin/env node
import fs from 'node:fs'
import path from 'node:path'
const root = process.cwd()
const required = [
  ['Single Avenize constitution','AVENIZE_CONSTITUTION.md'],
  ['Implementation guidance','DESIGN.md'],
  ['Design intelligence skill','.agents/skills/avenize-design-intelligence/SKILL.md'],
  ['Reference registry','docs/design/AVENIZE_DESIGN_REFERENCE_REGISTRY.md'],
  ['Executable constitution gate','scripts/check-avenize-constitution.mjs'],
  ['Constitution regression tests','scripts/test-avenize-constitution.mjs'],
]
const failures=[]
for(const [name,file] of required){const ok=fs.existsSync(path.join(root,file));console.log((ok?'PASS':'FAIL')+' '+name);if(!ok)failures.push(name)}
const read=(file)=>fs.readFileSync(path.join(root,file),'utf8')
for(const [name,file,needle] of [
 ['Implementation guidance subordinate','DESIGN.md','AVENIZE_CONSTITUTION.md'],
 ['Skill authority aligned','.agents/skills/avenize-design-intelligence/SKILL.md','AVENIZE_CONSTITUTION.md'],
 ['Reference registry aligned','docs/design/AVENIZE_DESIGN_REFERENCE_REGISTRY.md','AVENIZE_CONSTITUTION.md'],
 ['Browser verification required','.agents/skills/avenize-design-intelligence/SKILL.md','real browser'],
 ['Industry adaptability required','AVENIZE_CONSTITUTION.md','Industry-native adaptability'],
]){
 const ok=exists(file)&&read(file).includes(needle);console.log((ok?'PASS':'FAIL')+' '+name);if(!ok)failures.push(name)
}
function exists(file){return fs.existsSync(path.join(root,file))}
if(failures.length){console.error('Avenize design intelligence gate: FAIL');process.exit(1)}
console.log('Avenize design intelligence gate: PASS')
