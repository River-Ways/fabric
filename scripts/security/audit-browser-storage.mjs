#!/usr/bin/env node
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
const files=execFileSync('git',['ls-files','--','src'],{encoding:'utf8'}).split(/\r?\n/).filter(Boolean).filter(file=>/\.(tsx?|jsx?)$/.test(file))
// Consent preferences are non-sensitive policy state, not authentication cookies or session credentials.
const findings=[],sensitiveKey=/(password|passwd|secret|token|access[_-]?token|refresh[_-]?token|api[_-]?key|private[_-]?key|otp|mfa|backup[_-]?code|authorization|session[_-]?cookie|auth[_-]?cookie)/i,sensitiveValue=/localStorage\.(setItem|getItem)\s*\(\s*['"][^'"]*(?:email|phone|name|address|password|token|secret|key|mfa|otp)[^'"]*['"]/i,legacyStorageAccess=/(?:localStorage|window\.localStorage)\.(?:setItem|getItem|removeItem)\s*\(\s*['"]avenize_(?:pending_business|oauth_pending|pending_invite)['"]/i
for(const file of files){const text=readFileSync(file,'utf8');text.split(/\r?\n/).forEach((line,i)=>{const lineNo=i+1;if(sensitiveKey.test(line)&&/localStorage|sessionStorage|indexedDB/i.test(line))findings.push(`${file}:${lineNo}: sensitive browser-storage key/pattern`);if(sensitiveValue.test(line))findings.push(`${file}:${lineNo}: likely PII persisted in localStorage`);if(legacyStorageAccess.test(line))findings.push(`${file}:${lineNo}: legacy onboarding/invite state must not use localStorage`)})}
if(findings.length){console.error('SECURITY: insecure browser-storage findings detected:');for(const finding of findings)console.error(`- ${finding}`);process.exit(1)}
console.log('SECURITY: browser-storage audit passed — no obvious sensitive storage patterns or legacy persistent onboarding/invite state found.')
