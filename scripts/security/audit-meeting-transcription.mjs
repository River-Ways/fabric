#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const source = readFileSync('supabase/functions/transcribe-meeting/index.ts', 'utf8')
const failures = []
if (!/parseStrictJsonObject/.test(source)) failures.push('transcription must reject malformed and oversized request bodies')
if (!/rejectUnknownFields\(body,\s*\['meeting_id',\s*'storage_path',\s*'duration_seconds'\]\)/.test(source)) failures.push('transcription must reject unknown request fields')
if (!/storagePath\.startsWith\(\x60meetings\/\$\{meetingId\}\/\x60\)/.test(source)) failures.push('transcription path must be scoped to the requested meeting')
if (!/from\(['"]meeting_media['"]\).*?eq\(['"]meeting_id['"],\s*meetingId\).*?eq\(['"]storage_path['"],\s*storagePath\)/s.test(source)) failures.push('transcription must verify a registered media row for this exact meeting and path')
if (!/from\(['"]meetings['"]\).*?eq\(['"]id['"],\s*meetingId\)/s.test(source)) failures.push('transcription must resolve the requested meeting before tenant authorization')
if (!/from\(['"]staff['"]\).*?eq\(['"]user_id['"],\s*user\.id\).*?eq\(['"]business_id['"],\s*meeting\.business_id\).*?eq\(['"]active['"],\s*true\)/s.test(source)) failures.push('transcription must verify active caller membership in the exact meeting tenant')
if (!/select\(['"]id,business_id,staff_id['"]\)/.test(source) || !/staffIds\.includes\(meeting\.staff_id\)/.test(source)) failures.push('transcription must authorize the meeting organizer through the exact-tenant staff set')
if (!/from\(['"]meeting_participants['"]\).*?eq\(['"]meeting_id['"],\s*meetingId\).*?in\(['"]staff_id['"],\s*staffIds\)/s.test(source)) failures.push('non-organizer transcription requests must prove explicit staff participation')

if (failures.length) {
  console.error('SECURITY: meeting transcription audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: meeting transcription audit passed — bounded payload and tenant-bound media lookup.')
