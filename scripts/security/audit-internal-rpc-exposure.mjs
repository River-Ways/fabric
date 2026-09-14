#!/usr/bin/env node
/**
 * Prevent internal database helpers from becoming frontend-callable RPCs.
 * The matching migration revokes PUBLIC/anon/authenticated EXECUTE; this
 * audit prevents a later UI change from depending on those internal helpers.
 */
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'

const internal = new Set([
  'advance_action_step', 'advance_incident', 'advance_migration', 'apply_goods_receipt',
  'audit_procurement_event', 'audit_property_commission', 'audit_row_change', 'audit_signature_event',
  'award_xp', 'award_xp_with_streak', 'cancel_registration', 'check_achievements', 'check_in_attendee',
  'cleanup_expired_rate_limits', 'cleanup_golden_datasets', 'decide_timesheet', 'deny_time_off',
  'detect_contracts_expiring', 'detect_contracts_expiring_all', 'detect_customer_inactive_all',
  'detect_payroll_due', 'detect_payroll_due_all', 'emit_campaign_converted', 'emit_deal_lost',
  'emit_deal_won', 'emit_inventory_low', 'emit_invoice_overdue', 'emit_payment_received',
  'emit_project_delayed', 'emit_staff_event', 'emit_staff_joined', 'emit_task_completed',
  'enforce_approval_on_status_change', 'execute_automation_action', 'execute_due_automations',
  'handler_derive_relationships', 'handler_propagate_capture', 'handler_update_entity_freshness',
  'increment_automation_stats', 'increment_saved_search_use', 'increment_user_learning',
  'maintain_task_actual_hours', 'mark_automation_run_failed', 'mark_automation_run_success',
  'notify_email_channel',
])

const files = execFileSync('git', ['ls-files', '--', 'src'], { encoding: 'utf8' })
  .split(/\r?\n/)
  .filter((file) => /\.(tsx?|jsx?)$/.test(file))

const findings = []
const rpcPattern = /\.rpc\(\s*['"]([a-zA-Z_][\w]*)['"]/g

for (const file of files) {
  const text = readFileSync(file, 'utf8')
  for (const match of text.matchAll(rpcPattern)) {
    if (internal.has(match[1])) {
      const line = text.slice(0, match.index).split(/\r?\n/).length
      findings.push(`${file}:${line}: frontend directly calls internal RPC ${match[1]}`)
    }
  }
}

if (findings.length) {
  console.error('SECURITY: internal RPC exposure detected:')
  for (const finding of findings) console.error(`- ${finding}`)
  process.exit(1)
}

console.log('SECURITY: internal RPC exposure audit passed — no frontend calls internal helpers.')
