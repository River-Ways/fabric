#!/usr/bin/env node
import fs from 'node:fs'
import path from 'node:path'

const root = process.cwd()
const required = [
  ['Avenize design constitution','AVENIZE-DESIGN-CONSTITUTION.md'],
  ['Avenize brand constitution','AVENIZE-BRAND-CONSTITUTION.md'],
  ['Implementation design rules','DESIGN.md'],
  ['Design intelligence skill','.agents/skills/avenize-design-intelligence/SKILL.md'],
  ['Reference registry','docs/design/AVENIZE_DESIGN_REFERENCE_REGISTRY.md'],
  ['Existing design sweep','scripts/design-constitution-sweep.mjs'],
]
const failures=[]
for (const [name,file] of required) {
 const ok=fs.existsSync(path.join(root,file))
 console.log((ok?'PASS':'FAIL')+' '+name)
 if(!ok) failures.push(name)
}
const design=fs.readFileSync(path.join(root,'DESIGN.md'),'utf8')
const skill=fs.readFileSync(path.join(root,'.agents/skills/avenize-design-intelligence/SKILL.md'),'utf8')
const registry=fs.readFileSync(path.join(root,'docs/design/AVENIZE_DESIGN_REFERENCE_REGISTRY.md'),'utf8')
for (const [name,text,needle] of [
 ['External references subordinate',design,'External references are inputs, not authorities.'],
 ['Principles not screenshots',skill,'Extract principles, not screenshots'],
 ['Normalization chain',registry,'Reference → principle → Avenize pattern'],
 ['Browser verification',skill,'Verify rendered UI in a real browser'],
 ['Legacy anti-regression',registry,'obsolete Avenize visual language'],
 ['VibeUI reference registered',registry,'VibeUI.online'],
 ['GetLayer reference registered',registry,'GetLayer'],
 ['Textura reference registered',registry,'Textura'],
 ['Brand boundaries documented',registry,"River Ways' corporate identity"],
]) {
 const ok=text.includes(needle)
 console.log((ok?'PASS':'FAIL')+' '+name)
 if(!ok) failures.push(name)
}
if(failures.length){console.error('Avenize design intelligence gate: FAIL');process.exit(1)}
console.log('Avenize design intelligence gate: PASS')