import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'

const permissions = readFileSync(
  'supabase/migrations/20261116120000_riverways_explicit_platform_permissions.sql',
  'utf8',
)
const operational = readFileSync(
  'supabase/migrations/20261116140000_riverways_ops_reader_permissions.sql',
  'utf8',
)
const accounts = readFileSync(
  'supabase/migrations/20261116141000_riverways_account_rpc_permissions.sql',
  'utf8',
)

function functionBody(source: string, name: string): string {
  const normalized = source.toLowerCase()
  const start = normalized.indexOf(`create or replace function public.${name.toLowerCase()}`)
  if (start < 0) throw new Error(`Missing function: ${name}`)
  const terminators = ['$$;', '$body$;', '$$ language', '$body$ language']
    .map((delimiter) => normalized.indexOf(delimiter, start))
    .filter((index) => index >= 0)
  const end = Math.min(...terminators)
  if (!Number.isFinite(end)) throw new Error(`Missing SQL function terminator: ${name}`)
  return source.slice(start, end + (normalized.startsWith('$$;', end) ? 3 : normalized.startsWith('$body$;', end) ? 7 : 2))
}

describe('River Ways platform permission boundaries', () => {
  it('keeps platform grants inaccessible to client roles', () => {
    expect(permissions).toContain('revoke all on public.riverways_platform_role_grants from public, anon, authenticated')
    expect(permissions).toContain('revoke all on public.riverways_platform_role_audit from public, anon, authenticated')
    expect(permissions).toContain('grant execute on function public.riverways_grant_platform_role(uuid,text,text,uuid) to service_role')
    expect(permissions).toContain('grant execute on function public.riverways_revoke_platform_role(uuid,text,text,uuid) to service_role')
  })

  it('requires service role, an active owner and an allowlisted actor for grants and revocations', () => {
    for (const name of ['riverways_grant_platform_role', 'riverways_revoke_platform_role']) {
      const body = functionBody(permissions, name)
      expect(body).toContain("coalesce(auth.role(), '') <> 'service_role'")
      expect(body).toContain("g.role_key = 'platform_owner'")
      expect(body).toContain('perform 1 from public.riverways_platform_role_grants')
      expect(body).toContain('for update')
      expect(body).toContain('if not found then')
      expect(body).toContain('join public.riverways_admins a on lower(a.email) = lower(u.email)')
      expect(body).toContain('actor must remain an explicitly allowlisted River Ways operator')
      expect(body).toContain('for share of u, a')
    }
    const grant = functionBody(permissions, 'riverways_grant_platform_role')
    expect(grant).toContain('where u.id = p_user_id')
    expect(grant).toContain('target must already be an explicitly allowlisted River Ways operator')
  })

  it('prevents removal of the last active platform owner', () => {
    const body = functionBody(permissions, 'riverways_revoke_platform_role')
    expect(body).toContain('cannot revoke the last active platform owner')
    expect(body).toContain('order by user_id, id')
    expect(body).toContain('for update')
    expect(body.indexOf('order by user_id, id')).toBeLessThan(
      body.indexOf('actor must hold an active platform_owner grant'),
    )
  })

  it('fails closed for unknown permissions and requires an explicit active grant', () => {
    const body = functionBody(operational, 'has_riverways_permission')
    expect(body).toContain('else false')
    expect(body).toContain('g.revoked_at is null')
    expect(body).toContain('coalesce(public.is_riverways_admin(), false)')
  })

  it('limits security and raw error readers to their dedicated permissions', () => {
    const security = functionBody(operational, 'riverways_security_center')
    const errors = functionBody(operational, 'riverways_error_center')
    expect(security).toContain("has_riverways_permission('security.audit.read')")
    expect(errors).toContain("has_riverways_permission('platform.errors.read')")
    expect(security).not.toContain('is_riverways_admin()')
    expect(errors).not.toContain('is_riverways_admin()')
    expect(security).toContain("'rls_violations', null")
    expect(security).toContain("'tenant_isolation_violations', null")
    expect(security).not.toContain("'rls_violations', 0")
    const activityUi = readFileSync('src/components/riverways/ActivityPanels.tsx', 'utf8')
    expect(activityUi).toContain("d.rls_violations == null ? 'Not measured'")
    expect(activityUi).toContain("d.tenant_isolation_violations == null ? 'Not measured'")
  })

  it('separates account directory reads from account-label writes', () => {
    const list = functionBody(accounts, 'riverways_admin_list_accounts')
    const assign = functionBody(accounts, 'riverways_assign_account_type')
    expect(list).toContain("has_riverways_permission('platform.accounts.read')")
    expect(assign).toContain("has_riverways_permission('platform.accounts.manage')")
    expect(list).not.toContain('is_riverways_admin()')
    expect(list).toContain("length(coalesce(p_search, '')) > 120")
    expect(assign).not.toContain('is_riverways_admin()')
    expect(assign).toContain('assigned_by, updated_at')
    expect(assign).toContain('auth.uid()')
  })

  it('restricts payment investigation to finance roles and bounds email lookups', () => {
    const payment = readFileSync(
      'supabase/migrations/20261116142000_riverways_payment_investigation_permission.sql',
      'utf8',
    )
    const body = functionBody(payment, 'riverways_payment_investigation')
    expect(body).toContain("has_riverways_permission('finance.operations')")
    expect(body).not.toContain('is_riverways_admin()')
    expect(body).toContain('least(greatest(p_days, 1), 365)')
    expect(body).toContain("length(coalesce(p_email, '')) > 320")
    expect(body).toContain("length(coalesce(p_reference, '')) > 200")
    expect(body).toContain('set search_path = public, pg_temp')
  })

  it('restricts billing summaries to finance roles', () => {
    const billing = readFileSync(
      'supabase/migrations/20261116143000_riverways_billing_reader_permission.sql',
      'utf8',
    )
    const body = functionBody(billing, 'riverways_billing_activity')
    expect(body).toContain("has_riverways_permission('finance.operations')")
    expect(body).not.toContain('is_riverways_admin()')
    expect(body).toContain('set search_path = public, pg_temp')
  })

  it('limits aggregate platform analytics to operational-read permission', () => {
    const analytics = readFileSync(
      'supabase/migrations/20261116144000_riverways_analytics_reader_permission.sql',
      'utf8',
    )
    const body = functionBody(analytics, 'riverways_platform_analytics')
    expect(body).toContain("has_riverways_permission('platform.operations.read')")
    expect(body).not.toContain('is_riverways_admin()')
    expect(body).toContain('set search_path = public, pg_temp')
    expect(body).toContain('count(distinct actor_id)')
    expect(body).not.toContain('actor_email')
    expect(body).not.toContain('payload')
  })

  it('limits identifiable AI activity and bounds its duration/row aggregations', () => {
    const ai = readFileSync(
      'supabase/migrations/20261116145000_riverways_ai_activity_permission.sql',
      'utf8',
    )
    const body = functionBody(ai, 'riverways_ai_activity')
    expect(body).toContain("has_riverways_permission('platform.ai_activity.read')")
    expect(body).not.toContain('is_riverways_admin()')
    expect(body).toContain('least(greatest(coalesce(p_limit,100),1),200)')
    expect(body).toContain("payload->>'duration_ms' ~")
    expect(body).toContain("then (payload->>'duration_ms')::numeric end")
    expect(body).toContain('set search_path = public, pg_temp')
    expect((ai.match(/create or replace function/gi) ?? [])).toHaveLength(2)
    expect((ai.match(/as \$\$/g) ?? [])).toHaveLength(2)
    expect((ai.match(/\$\$;/g) ?? [])).toHaveLength(2)
    expect(ai.trim()).toMatch(/end\s+\$\$;$/)
    expect((ai.match(/then \(payload->>'duration_ms'\)::numeric end/g) ?? [])).toHaveLength(1)
  })

  it('restricts activity, organization activity and repair details to platform operators', () => {
    const activityMigration = readFileSync(
      'supabase/migrations/20261116146000_riverways_activity_integrity_permissions.sql',
      'utf8',
    )
    const activity = functionBody(activityMigration, 'riverways_activity_feed')
    const org = functionBody(activityMigration, 'riverways_org_activity')
    const healing = functionBody(activityMigration, 'riverways_self_healing')
    expect(activity).toContain("has_riverways_permission('platform.activity.read')")
    expect(activity).toContain('least(greatest(coalesce(p_limit,100),1),200)')
    expect(activity).toContain("length(coalesce(p_actor_email,'')) > 320")
    expect(org).toContain("has_riverways_permission('platform.org_activity.read')")
    expect(healing).toContain("has_riverways_permission('platform.integrity.read')")
    for (const body of [activity, org, healing]) {
      expect(body).not.toContain('is_riverways_admin()')
      expect(body).toContain('set search_path = public, pg_temp')
    }
  })

  it('reserves user activity and cross-system search for the platform owner', () => {
    const sensitive = readFileSync(
      'supabase/migrations/20261116147000_riverways_sensitive_search_permissions.sql',
      'utf8',
    )
    const user = functionBody(sensitive, 'riverways_user_activity')
    const search = functionBody(sensitive, 'riverways_global_search')
    expect(user).toContain("has_riverways_permission('platform.user_activity.read')")
    expect(user).toContain("length(coalesce(p_email,'')) > 320")
    expect(search).toContain("has_riverways_permission('platform.global_search.read')")
    expect(search).toContain('length(v_q) > 120')
    for (const body of [user, search]) {
      expect(body).not.toContain('is_riverways_admin()')
      expect(body).toContain('set search_path = public, pg_temp')
    }
  })

  it('restricts global payment closeout and pending-request readers to finance', () => {
    const payment = readFileSync(
      'supabase/migrations/20261116148000_riverways_payment_read_permissions.sql',
      'utf8',
    )
    const closeout = functionBody(payment, 'payment_closeout_report')
    const pending = functionBody(payment, 'pending_payment_requests')
    expect(closeout).toContain("has_riverways_permission('finance.operations')")
    expect(closeout).toContain('least(greatest(coalesce(p_days, 90), 1), 365)')
    expect(closeout).not.toContain('is_riverways_admin()')
    expect(pending).toContain("has_riverways_permission('finance.operations')")
    expect(pending).not.toContain('is_riverways_admin()')
    expect(payment).not.toContain('get_plan_features')
    expect(payment).not.toContain('update public.business_entitlements')
  })

  it('keeps the shared permission map complete and gates payment confirmation', () => {
    const permissionMigration = readFileSync(
      'supabase/migrations/20261116149000_riverways_permission_map_and_payment_confirmation.sql',
      'utf8',
    )
    const helper = functionBody(permissionMigration, 'has_riverways_permission')
    const confirm = functionBody(permissionMigration, 'confirm_plan_payment')
    const migrationPaths = [
      '20261116120000_riverways_explicit_platform_permissions.sql',
      '20261116140000_riverways_ops_reader_permissions.sql',
      '20261116141000_riverways_account_rpc_permissions.sql',
      '20261116142000_riverways_payment_investigation_permission.sql',
      '20261116143000_riverways_billing_reader_permission.sql',
      '20261116144000_riverways_analytics_reader_permission.sql',
      '20261116145000_riverways_ai_activity_permission.sql',
      '20261116146000_riverways_activity_integrity_permissions.sql',
      '20261116147000_riverways_sensitive_search_permissions.sql',
      '20261116148000_riverways_payment_read_permissions.sql',
      '20261116149000_riverways_permission_map_and_payment_confirmation.sql',
      '20261116150000_riverways_governance_and_privacy_owner_gate.sql',
    ]
    const referencedPermissions = new Set(
      migrationPaths.flatMap((file) => {
        const source = readFileSync(`supabase/migrations/${file}`, 'utf8')
        return [...source.matchAll(/has_riverways_permission\('([^']+)'\)/g)].map((match) => match[1])
      }),
    )
    for (const permission of referencedPermissions) {
      expect(helper).toContain(`when '${permission}' then`)
    }
    expect(helper).toContain("when 'platform.user_activity.read' then g.role_key = 'platform_owner'")
    expect(helper).toContain("when 'platform.global_search.read' then g.role_key = 'platform_owner'")
    expect(helper).toContain("when 'finance.payment.confirm' then g.role_key in ('platform_owner','finance_admin')")
    const mappedPermissions = [...helper.matchAll(/when '([^']+)' then/g)].map((match) => match[1])
    expect(new Set(mappedPermissions).size).toBe(mappedPermissions.length)
    expect(helper).toContain('else false')
    expect(confirm).toContain("has_riverways_permission('finance.payment.confirm')")
    expect(confirm).toContain('length(p_reference) > 128')
    expect(confirm).toContain('confirmed_by = auth.uid()')
    expect(confirm).toContain('for update')
    expect(confirm).not.toContain('is_riverways_admin()')
    expect(confirm).toContain('set search_path = public, pg_temp')
  })

  it('reserves governance control-plane and account-deletion PII for platform owner', () => {
    const ownerGate = readFileSync(
      'supabase/migrations/20261116150000_riverways_governance_and_privacy_owner_gate.sql',
      'utf8',
    )
    const guard = functionBody(ownerGate, '_governance_guard')
    const deletion = functionBody(ownerGate, 'riverways_account_deletion_queue')
    const governance = readFileSync('supabase/migrations/20260825160000_governance_engine.sql', 'utf8')
    for (const name of [
      'log_governance_event', 'create_incident', 'transition_incident', 'incidents_feed',
      'governance_overview', 'create_human_decision', 'decide_human_decision', 'decisions_feed',
      'queue_autonomy_action', 'record_autonomy_attempt', 'autonomy_feed', 'record_audit',
      'search_audit', 'publish_compliance_report', 'governance_self_health',
    ]) {
      expect(functionBody(governance, name)).toContain('_governance_guard()')
    }
    expect(guard).toContain("has_riverways_permission('platform.governance')")
    const ownerGateAcl = ownerGate.toLowerCase()
    expect(ownerGateAcl).toContain('revoke all on function public._governance_guard() from public, anon, authenticated')
    expect(ownerGateAcl).toContain('revoke all on function public.riverways_account_deletion_queue(text,integer) from public, anon')
    expect(ownerGateAcl).toContain('grant execute on function public.riverways_account_deletion_queue(text,integer) to authenticated')
    expect(deletion).toContain("has_riverways_permission('platform.governance')")
    expect(deletion).toContain('LIMIT LEAST(GREATEST(COALESCE(p_limit, 100), 1), 200)')
    expect(deletion).not.toContain('is_riverways_admin()')
    expect(deletion).toContain('SET search_path = public, pg_temp')
    const normalizedOwnerGate = ownerGate.toLowerCase().replace(/\s+/g, ' ')
    for (const statement of [
      'log_governance_event(text,text,text,text,text,jsonb,uuid,uuid,text)',
      'create_incident(text,text,text,text,text,uuid)',
      'transition_incident(uuid,text,text)',
      'incidents_feed(integer)',
      'governance_overview()',
      'create_human_decision(text,text,text,jsonb,jsonb,boolean)',
      'decide_human_decision(uuid,text,text)',
      'decisions_feed(text,integer)',
      'queue_autonomy_action(text,integer,integer,jsonb,integer,jsonb)',
      'record_autonomy_attempt(uuid,boolean,text)',
      'autonomy_feed(integer)',
      'record_audit(text,text,text,jsonb,jsonb,text,text,jsonb,jsonb)',
      'search_audit(text,text,integer)',
      'publish_compliance_report(jsonb,text,text)',
      'governance_self_health()',
    ]) {
      expect(normalizedOwnerGate).toContain(`alter function public.${statement} set search_path = public, pg_temp`)
    }
  })

  it('removes PUBLIC and anon execution from sensitive platform RPCs', () => {
    const rpcAcl = [
      ['20261116140000_riverways_ops_reader_permissions.sql', ['riverways_security_center()', 'riverways_error_center()']],
      ['20261116141000_riverways_account_rpc_permissions.sql', ['riverways_admin_list_accounts(text)', 'riverways_assign_account_type(uuid,text)']],
      ['20261116142000_riverways_payment_investigation_permission.sql', ['riverways_payment_investigation(text,text,integer)']],
      ['20261116143000_riverways_billing_reader_permission.sql', ['riverways_billing_activity()']],
      ['20261116144000_riverways_analytics_reader_permission.sql', ['riverways_platform_analytics()']],
      ['20261116145000_riverways_ai_activity_permission.sql', ['riverways_ai_activity(integer)']],
      ['20261116146000_riverways_activity_integrity_permissions.sql', ['riverways_activity_feed(integer,text,text,uuid,text)', 'riverways_org_activity(uuid)', 'riverways_self_healing()']],
      ['20261116147000_riverways_sensitive_search_permissions.sql', ['riverways_user_activity(text)', 'riverways_global_search(text)']],
      ['20261116148000_riverways_payment_read_permissions.sql', ['payment_closeout_report(integer)', 'pending_payment_requests()']],
      ['20261116149000_riverways_permission_map_and_payment_confirmation.sql', ['confirm_plan_payment(text)']],
    ] as const

    for (const [file, functions] of rpcAcl) {
      const source = readFileSync(`supabase/migrations/${file}`, 'utf8').toLowerCase()
      for (const signature of functions) {
        const qualified = `public.${signature}`
        expect(source).toContain(`revoke all on function ${qualified} from public, anon`)
        expect(source).toContain(`grant execute on function ${qualified} to authenticated, service_role`)
      }
    }
  })

  it('documents a fail-closed, auditable first-owner bootstrap without automatic promotion', () => {
    const runbook = readFileSync('docs/security/RIVERWAYS_FIRST_OWNER_BOOTSTRAP.md', 'utf8')
    expect(runbook).toContain('REPLACE_WITH_VERIFIED_AUTH_USER_UUID')
    expect(runbook).toContain('REPLACE_WITH_OPERATOR_ID_AND_APPROVAL_REFERENCE')
    expect(runbook).toContain('pg_advisory_xact_lock(741928, 1)')
    expect(runbook).toContain("role_key = 'platform_owner' and revoked_at is null")
    expect(runbook).toContain('join public.riverways_admins a on lower(a.email) = lower(u.email)')
    expect(runbook).toContain('for share of u, a')
    expect(runbook).toContain("'bootstrap_operator'")
    expect(runbook).toContain('actor_user_id is null')
    expect(runbook).toContain('does not authorize production execution')
    expect(runbook).toContain('Do not identify the person by email alone')
  })

  it('keeps the account type label from becoming an authorization primitive', () => {
    expect(accounts).toContain('account_type text not null check')
    expect(accounts).toContain('Account labels remain metadata only')
    expect(accounts).not.toContain('has_riverways_permission(p_account_type)')
  })
})
