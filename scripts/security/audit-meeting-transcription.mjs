#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const source = readFileSync('supabase/functions/transcribe-meeting/index.ts', 'utf8')
const failures = []
if (!/parseStrictJsonObject/.test(source)) failures.push('transcription must reject malformed and oversized request bodies')
if (!/rejectUnknownFields\(body,\s*\['meeting_id',\s*'storage_path',\s*'duration_seconds'\]\)/.test(source)) failures.push('transcription must reject unknown request fields')
if (!/storagePath\.startsWith\(\x60meetings\/\$\{meetingId\}\/\x60\)/.test(source)) failures.push('transcription path must be scoped to the requested meeting')
if (!/from\(['"]meeting_media['"]\).*?eq\(['"]meeting_id['"],\s*meetingId\).*?eq\(['"]storage_path['"],\s*storagePath\)/s.test(source)) failures.push('transcription must verify a registered media row for this exact meeting and path')
if (!/from\(['"]meeting_captures['"]\).*?eq\(['"]meeting_id['"],\s*meetingId\).*?eq\(['"]storage_path['"],\s*storagePath\)/s.test(source)) failures.push('transcription must recheck any paired capture row before a service-role download')
if (!/pairedCapture\.scan_status\s*!==\s*['"]clean['"]/.test(source) || !/pairedCapture\.processing_status\s*!==\s*['"]available['"]/.test(source)) failures.push('transcription must fail closed on a non-clean or unavailable paired capture')
if (!/media\.deleted_at\s*!==\s*null/.test(source) || !/pairedCapture\.deleted_at\s*!==\s*null/.test(source)) failures.push('transcription must reject soft-deleted media and paired captures')
if (!/from\(['"]meetings['"]\).*?eq\(['"]business_id['"],\s*staff\.business_id\)/s.test(source)) failures.push('transcription must verify meeting tenant ownership')
if (!/select\(['"]id,business_id,staff_id['"]\)/.test(source) || !/meeting\.staff_id\s*!==\s*staff\.id/.test(source)) failures.push('transcription must identify and authorize the meeting organizer')
if (!/from\(['"]meeting_participants['"]\).*?eq\(['"]meeting_id['"],\s*meetingId\).*?eq\(['"]staff_id['"],\s*staff\.id\)/s.test(source)) failures.push('non-organizer transcription requests must prove explicit staff participation')

if (failures.length) {
  console.error('SECURITY: meeting transcription audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: meeting transcription audit passed — bounded payload and tenant-bound media lookup.')
