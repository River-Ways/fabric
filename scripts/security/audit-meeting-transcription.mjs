#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const source = readFileSync('supabase/functions/transcribe-meeting/index.ts', 'utf8')
const failures = []
if (!/parseStrictJsonObject/.test(source)) failures.push('transcription must reject malformed and oversized request bodies')
if (!/rejectUnknownFields\(body,\s*\['meeting_id',\s*'storage_path',\s*'duration_seconds',\s*'business_id'\]\)/.test(source)) failures.push('transcription must reject unknown request fields')
if (!/storagePath\.startsWith\(\x60meetings\/\$\{meetingId\}\/\x60\)/.test(source)) failures.push('transcription path must be scoped to the requested meeting')
if (!/from\(['"]meeting_media['"]\).*?eq\(['"]meeting_id['"],\s*meetingId\).*?eq\(['"]storage_path['"],\s*storagePath\)/s.test(source)) failures.push('transcription must verify a registered media row for this exact meeting and path')
if (!/from\(['"]meetings['"]\).*?eq\(['"]business_id['"],\s*staff\.business_id\)/s.test(source)) failures.push('transcription must verify meeting tenant ownership')
if (!/select\(['"]id,business_id,staff_id['"]\)/.test(source) || !/meeting\.staff_id\s*!==\s*staff\.id/.test(source)) failures.push('transcription must identify and authorize the meeting organizer')
if (!/from\(['"]meeting_participants['"]\).*?eq\(['"]meeting_id['"],\s*meetingId\).*?eq\(['"]staff_id['"],\s*staff\.id\)/s.test(source)) failures.push('non-organizer transcription requests must prove explicit staff participation')
if (!/update\(\{transcript_status:\s*['"]processing['"]\}\)[\s\S]*?\.eq\(['"]business_id['"],\s*staff\.business_id\)[\s\S]*?\.or\(['"]transcript_status\.is\.null,transcript_status\.in\.\(none,queued,pending,failed\)['"]\)/.test(source)) failures.push('transcription must atomically claim an eligible meeting in the selected business')
if (!/if\(saveError\)\s*\{[\s\S]*?transcript_status:\s*['"]failed['"][\s\S]*?return json/.test(source)) failures.push('failed transcript persistence must release the processing state')

if (failures.length) {
  console.error('SECURITY: meeting transcription audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: meeting transcription audit passed — bounded payload and tenant-bound media lookup.')
