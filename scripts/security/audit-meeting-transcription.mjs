#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const source = readFileSync('supabase/functions/transcribe-meeting/index.ts', 'utf8')
const rpcMigration = readFileSync('supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_meeting_transcript_save_explicit_business.sql', 'utf8')
const failures = []
if (!/parseStrictJsonObject/.test(source)) failures.push('transcription must reject malformed and oversized request bodies')
if (!/rejectUnknownFields\(body,\s*\['meeting_id',\s*'storage_path',\s*'duration_seconds',\s*'business_id'\]\)/.test(source)) failures.push('transcription must reject unknown request fields')
if (!/storagePath\.startsWith\(\x60meetings\/\$\{meetingId\}\/\x60\)/.test(source)) failures.push('transcription path must be scoped to the requested meeting')
if (!/from\(['"]meeting_media['"]\).*?eq\(['"]meeting_id['"],\s*meetingId\).*?eq\(['"]storage_path['"],\s*storagePath\)/s.test(source)) failures.push('transcription must verify a registered media row for this exact meeting and path')
if (!/from\(['"]meetings['"]\).*?eq\(['"]business_id['"],\s*staff\.business_id\)/s.test(source)) failures.push('transcription must verify meeting tenant ownership')
if (!/select\(['"]id,business_id,created_by,visibility['"]\)/.test(source) || !/meeting\.created_by\s*!==\s*staff\.id/.test(source)) failures.push('transcription must load visibility and authorize the canonical meeting host identity (created_by)')
if (!/meeting\.visibility\s*===\s*['"]private['"]\s*&&\s*meeting\.created_by\s*!==\s*staff\.id/.test(source)) failures.push('private meeting transcription must be restricted to the organizer')
if (!/from\(['"]meeting_participants['"]\).*?eq\(['"]meeting_id['"],\s*meetingId\).*?eq\(['"]staff_id['"],\s*staff\.id\).*?in\(['"]status['"],\s*\[['"]invited['"],\s*['"]joined['"],\s*['"]left['"]\]\)/s.test(source)) failures.push('removed or declined participants must not access meeting recordings')
if (!/from\(['"]meeting_participants['"]\).*?eq\(['"]meeting_id['"],\s*meetingId\).*?eq\(['"]staff_id['"],\s*staff\.id\)/s.test(source)) failures.push('non-organizer transcription requests must prove explicit staff participation')
if (!/update\(\{transcript_status:\s*['"]processing['"]\}\)[\s\S]*?\.eq\(['"]business_id['"],\s*staff\.business_id\)[\s\S]*?\.or\(['"]transcript_status\.is\.null,transcript_status\.in\.\(none,queued,pending,failed\)['"]\)/.test(source)) failures.push('transcription must atomically claim an eligible meeting in the selected business')
if (!/const markTranscriptFailed\s*=\s*async/.test(source)) failures.push('all failure paths must use the shared compare-and-set failure transition')
if ((source.match(/markTranscriptFailed\(admin,meetingId,staff\.business_id\)/g) || []).length !== 3) failures.push('download, provider, and persistence failures must all use the tenant-scoped transition')
if (!/\.eq\(['"]business_id['"],businessId\)[\s\S]*?\.eq\(['"]transcript_status['"],'processing'\)[\s\S]*?\.select\(['"]id['"]\)[\s\S]*?\.maybeSingle\(\)/.test(source)) failures.push('failure transition must be tenant-scoped, state-conditional, and verify an affected row')
if (/update\(\{transcript_status:\s*['"]failed['"]\}\)[\s\S]{0,160}\.eq\(['"]id['"],meetingId\)(?![\s\S]{0,100}\.eq\(['"]business_id['"])/.test(source)) failures.push('unscoped failure status updates are forbidden')


if (!/model:\s*['"]gpt-4o-mini['"]/.test(source)) failures.push('meeting summary generation must use the configured supported Responses API model identifier')
if (!/admin\.rpc\(['"]save_transcript['"]/.test(source) || !/p_actor_user_id:\s*user\.id/.test(source)) failures.push('transcript persistence must use the server-only RPC with the JWT-verified actor id')
if (!/\.eq\(['"]business_id['"],\s*staff\.business_id\)/.test(source)) failures.push('the selected business must be verified before transcript persistence')
if (/userClient\.rpc\(['"]save_transcript['"]/.test(source)) failures.push('clients must not execute the transcript persistence RPC directly')
if (!/p_actor_user_id uuid/.test(rpcMigration) || !/s\.user_id = p_actor_user_id/.test(rpcMigration)) failures.push('transcript RPC must validate the JWT-verified actor id against active tenant membership')
if (!/COALESCE\(m\.visibility,\s*'business'\)\s*<>\s*'private'[\s\S]*?m\.visibility\s*=\s*'private'[\s\S]*?m\.created_by\s*=\s*v_staff_id/.test(rpcMigration)) failures.push('transcript RPC must enforce organizer-only access for private meetings')
if (!/REVOKE ALL ON FUNCTION public\.save_transcript\(uuid, uuid, text, text, integer, jsonb, text, text\[\]\) FROM PUBLIC, anon, authenticated, service_role/.test(rpcMigration)) failures.push('transcript persistence must be revoked from public, anon, authenticated, and service_role before granting narrowly')
if (!/GRANT EXECUTE ON FUNCTION public\.save_transcript\(uuid, uuid, text, text, integer, jsonb, text, text\[\]\) TO service_role/.test(rpcMigration)) failures.push('only the service role may execute the actor-explicit transcript persistence RPC')
if (/update\(\{transcript_status:\s*['"]completed['"]/.test(source)) failures.push('completion must be committed by the guarded transcript RPC')

if (failures.length) {
  console.error('SECURITY: meeting transcription audit failed:')
  failures.forEach((failure) => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: meeting transcription audit passed — caller-authenticated, tenant-bound lifecycle and media access.')
