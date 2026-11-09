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
if(findings.length){console.error('SECURITY: unsafe pull-request workflow capabilities detected:');for(const finding of findings)console.error(`- ${finding}`);process.exit(1)}
console.log('SECURITY: pull-request workflow safety audit passed.')
