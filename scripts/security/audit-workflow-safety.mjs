#!/usr/bin/env node
import { readdirSync, readFileSync } from 'node:fs'
import { join } from 'node:path'
const root='.github/workflows', findings=[]
for(const file of readdirSync(root).filter(name=>/\.(yml|yaml)$/.test(name))){const path=join(root,file),text=readFileSync(path,'utf8');
for(const [index,line] of text.split(/\r?\n/).entries()){const match=line.match(/^\s*(?:-\s*)?uses:\s*([^\s#]+)/);if(!match)continue;const target=match[1].split(/\s+#/)[0],at=target.lastIndexOf('@');if(at<0)continue;const action=target.slice(0,at),ref=target.slice(at+1);if(action.startsWith('./')||action.startsWith('docker://'))continue;if(!/^[a-f0-9]{40}$/i.test(ref))findings.push(`${path}:${index+1}: action ${action} uses mutable ref ${ref}`)}
if(!/(^|\n)\s*pull_request\s*:/.test(text))continue;if(/contents:\s*write/.test(text))findings.push(`${path}: pull_request workflow requests contents: write`);if(/\bgit\s+push\b/.test(text))findings.push(`${path}: pull_request workflow can execute git push`);if(/uses:\s*actions\/checkout@[^\n]+\n(?:.|\n)*?persist-credentials:\s*true/.test(text))findings.push(`${path}: pull_request workflow leaves checkout credentials persisted`)}
if(findings.length){console.error('SECURITY: unsafe pull-request workflow capabilities detected:');for(const finding of findings)console.error(`- ${finding}`);process.exit(1)}
console.log('SECURITY: pull-request workflow safety audit passed.')
