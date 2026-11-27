#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const source = readFileSync('supabase/functions/capture-process/index.ts', 'utf8')
const failures = []

if (!/\.auth\.getUser\(token\)/.test(source)) failures.push('capture processing must verify the caller JWT')
if (!/\.eq\(['"]user_id['"],\s*user\.id\)/.test(source)) failures.push('capture processing must bind the capture to the authenticated user')
if (!/\.eq\(['"]business_id['"],\s*capture\.business_id\)/.test(source)) failures.push('capture processing must bind staff to the capture business')
if (!/\.eq\(['"]active['"],\s*true\)/.test(source)) failures.push('capture processing must reject inactive staff memberships')
if (!/from\(['"]meetings['"]\)[\s\S]*?\.eq\(['"]id['"],\s*capture\.meeting_id\)[\s\S]*?\.eq\(['"]business_id['"],\s*capture\.business_id\)/.test(source)) failures.push('capture processing must verify the meeting belongs to the capture business')
if (!/if\s*\(!staff\)/.test(source) || !/if\s*\(!meeting\)/.test(source)) failures.push('capture processing must fail closed when either authorization lookup fails')

if (failures.length) {
  console.error('SECURITY: capture processing audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: capture processing audit passed — active user membership and meeting tenant checks are required.')
