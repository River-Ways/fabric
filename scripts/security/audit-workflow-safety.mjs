#!/usr/bin/env node
import { readdirSync, readFileSync } from 'node:fs'
import { join } from 'node:path'
const root='.github/workflows', findings=[]
const files=readdirSync(root).filter(name=>/\.(yml|yaml)$/.test(name))
for(const file of files){const path=join(root,file),text=readFileSync(path,'utf8');if(!/(^|\n)\s*pull_request\s*:/.test(text))continue;if(/contents:\s*write/.test(text))findings.push(`${path}: pull_request workflow requests contents: write`);if(/\bgit\s+push\b/.test(text))findings.push(`${path}: pull_request workflow can execute git push`);if(/uses:\s*actions\/checkout@[^\n]+\n(?:.|\n)*?persist-credentials:\s*true/.test(text))findings.push(`${path}: pull_request workflow leaves checkout credentials persisted`)}
// Repo-wide: never pipe an installer served from a mutable branch ref into a
// shell. The bytes fetched from `/main/...` can change under the job, so a
// pinned, reviewed install (release tarball, or a commit/tag URL) is required.
const pipeToShell=/(?:curl|wget)[^\n|]*\|\s*(?:sudo\s+)?(?:bash|sh)\b/
const mutableBranchRef=/(?:raw\.githubusercontent\.com\/[^\s/]+\/[^\s/]+\/(?:main|master|HEAD)\b|\/(?:main|master|HEAD)\/)/i
for(const file of files){const path=join(root,file);for(const line of readFileSync(path,'utf8').split('\n')){if(pipeToShell.test(line)&&mutableBranchRef.test(line))findings.push(`${path}: installer piped to a shell from a mutable branch ref (pin a release or commit)`)}}
// Duplicate mapping keys are resolved silently to the LAST occurrence by YAML,
// so a second `run:`/`uses:`/`with:` in one mapping drops the first without any
// error. That is how a real test invocation (tests/database/45_*) was silently
// dropped from a workflow step. Scan for a repeated key at the same indent
// within one mapping, accounting for sequence items ("- ") and block scalars.
function duplicateMappingKeys(text){
  const out=[]
  const lines=text.split('\n')
  const stack=[]
  let blockIndent=null
  for(let i=0;i<lines.length;i++){
    const raw=lines[i]
    const trimmed=raw.trim()
    const lead=raw.length-raw.replace(/^\s*/,'').length
    if(blockIndent!==null){
      if(!trimmed||lead>blockIndent)continue
      blockIndent=null
    }
    if(!trimmed||trimmed.startsWith('#'))continue
    let indent=lead, rest=trimmed, isItem=false
    if(rest==='-'||rest.startsWith('- ')){
      isItem=true
      indent=lead+2
      rest=rest.slice(1).trimStart()
      while(stack.length&&stack[stack.length-1].indent>=indent)stack.pop()
      stack.push({indent,keys:new Set()})
    }
    const m=rest.match(/^([A-Za-z0-9_.-]+):(\s|$)/)
    if(!m)continue
    if(!isItem){
      while(stack.length&&stack[stack.length-1].indent>indent)stack.pop()
      if(!(stack.length&&stack[stack.length-1].indent===indent))stack.push({indent,keys:new Set()})
    }
    const top=stack[stack.length-1]
    if(top.keys.has(m[1]))out.push(`duplicate mapping key '${m[1]}' at line ${i+1} (YAML keeps only the last occurrence)`)
    top.keys.add(m[1])
    if(/[|>][+-]?\s*$/.test(rest))blockIndent=indent
  }
  return out
}
for(const file of files){const path=join(root,file);for(const d of duplicateMappingKeys(readFileSync(path,'utf8')))findings.push(`${path}: ${d}`)}
if(findings.length){console.error('SECURITY: unsafe pull-request workflow capabilities detected:');for(const finding of findings)console.error(`- ${finding}`);process.exit(1)}
console.log('SECURITY: pull-request workflow safety audit passed.')
