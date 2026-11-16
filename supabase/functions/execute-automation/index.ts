/**
 * EXECUTE-AUTOMATION EDGE FUNCTION
 * 
 * Executes automation rules based on triggers.
 * This function is designed to be called:
 * 1. By database triggers when events occur
 * 2. By pg_cron on a schedule (e.g., every minute to check "due soon" triggers)
 * 
 * Supported actions:
 * - send_notification: Creates an in-app notification
 * - create_task: Creates a new task
 * - post_to_chat: Posts a message to a chat channel
 * - award_merit: Awards recognition points
 * - update_deal: Updates deal fields
 * 
 * Usage:
 * POST /functions/v1/execute-automation
 * Headers: X-Automation-Secret: <secret>
 * Body: { "trigger": "deal_won", "payload": { deal_id: "...", ... } }
 */

import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import type { SupabaseClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { resolveActiveStaffMembership } from '../_shared/active-business.ts'
import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-automation-secret',
}

interface AutomationPayload {
  trigger?: string
  payload?: Record<string, unknown>
  automation_id?: string // Optional: execute specific automation only
  business_id?: string // Required for users with multiple accessible businesses
  idempotency_key?: string // Stable identity for manual and scheduled invocations
}

interface Automation {
  id: string
  name: string
  trigger_type: string
  trigger_config: Record<string, unknown>
  run_count: number
  action_type: string
  action_config: Record<string, unknown>
  enabled: boolean
  business_id: string
  created_by: string | null
}

serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    const supabaseUrl = Deno.env.get('SUPABASE_URL')!
    const supabaseServiceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!

    // SECURITY: Verify the automation secret to prevent unauthorized callers
    // from triggering automations across all businesses. DB triggers pass this
    // via pg_net headers (set in app.settings.automation_secret).
    const automationSecret = Deno.env.get('AUTOMATION_SECRET')
    const providedSecret = req.headers.get('X-Automation-Secret')
    const authorization = req.headers.get('Authorization') || ''
    const supabase = createClient(supabaseUrl, supabaseServiceKey)

    const parsedBody = await parseStrictJsonObject(req)
    if (!parsedBody.ok) {
      return new Response(JSON.stringify({ error: parsedBody.error }), { status: parsedBody.status, headers: { ...corsHeaders, 'Content-Type': 'application/json' } })
    }
    const body = parsedBody.value as AutomationPayload
    if (rejectUnknownFields(parsedBody.value, ['trigger', 'payload', 'automation_id', 'business_id', 'idempotency_key']).length) {
      return new Response(JSON.stringify({ error: 'Unknown request fields' }), { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } })
    }
    const automation_id = body.automation_id
    let trigger = typeof body.trigger === 'string' ? body.trigger.trim() : ''
    const payload = body.payload
    const idempotencyKey = typeof body.idempotency_key === 'string' ? body.idempotency_key.trim() : ''
    let executionPayload: Record<string, unknown> =
      payload && typeof payload === 'object' && !Array.isArray(payload) ? payload : {}

    // Trusted backend callers use the automation secret. The database
    // scheduler's established contract is {automation_id,business_id}; infer
    // the schedule trigger only for that authenticated backend-only shape.
    const trustedBackendCaller = Boolean(automationSecret && providedSecret === automationSecret)
    const scheduledBackendRun = trustedBackendCaller && !trigger
      && typeof automation_id === 'string'
      && typeof body.business_id === 'string'
    if (scheduledBackendRun) trigger = 'schedule'

    // Authenticated users must resolve the explicitly selected business
    // through the server-owned accessible-business resolver.
    let callerBusinessId: string | null = null
    if (!trustedBackendCaller) {
      if (!authorization.startsWith('Bearer ')) {
        return new Response(JSON.stringify({ error: 'Unauthorized' }), { status: 401, headers: { ...corsHeaders, 'Content-Type': 'application/json' } })
      }
      const userClient = createClient(supabaseUrl, Deno.env.get('SUPABASE_ANON_KEY')!, { global: { headers: { Authorization: authorization } } })
      const { data: { user }, error: userError } = await userClient.auth.getUser()
      if (userError || !user) {
        return new Response(JSON.stringify({ error: 'Unauthorized' }), { status: 401, headers: { ...corsHeaders, 'Content-Type': 'application/json' } })
      }
      const resolution = await resolveActiveStaffMembership(userClient, user.id, body.business_id)
      if (!resolution.membership) {
        return new Response(JSON.stringify({ error: resolution.error }), { status: resolution.status, headers: { ...corsHeaders, 'Content-Type': 'application/json' } })
      }
      if (!resolution.membership.id) {
        return new Response(
          JSON.stringify({ error: 'Manual automation execution requires a direct active staff membership in the selected business.' }),
          { status: 403, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
        )
      }
      if (typeof automation_id !== 'string' || !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(automation_id)) {
        return new Response(JSON.stringify({ error: 'Authenticated manual runs require a valid automation_id' }), { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } })
      }
      callerBusinessId = resolution.membership.business_id
      // The UI's manual-run contract supplies only the actor. Never trust a
      // browser payload to impersonate a payment, deal, payroll, or other event.
      executionPayload = { user_id: user.id, ...(idempotencyKey ? { event_key: idempotencyKey } : {}) }
    }

    if (typeof trigger !== 'string' || !trigger.trim()) {
      return new Response(
        JSON.stringify({ error: 'Missing trigger parameter' }),
        { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }
    if (scheduledBackendRun && (!idempotencyKey || idempotencyKey.length > 200)) {
      return new Response(JSON.stringify({ error: 'Scheduled automation idempotency key is required' }), { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } })
    }
    if (scheduledBackendRun) executionPayload = { ...executionPayload, event_key: idempotencyKey }

    if (scheduledBackendRun && (
      !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(automation_id || '')
      || !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(body.business_id || '')
    )) {
      return new Response(JSON.stringify({ error: 'Scheduled automation identifiers are invalid' }), { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } })
    }

    // Find matching automations
    let query = supabase
      .from('automations')
      .select('*')
      .eq('trigger_type', trigger)
      .eq('enabled', true)

    if (automation_id) {
      query = query.eq('id', automation_id)
    }
    if (callerBusinessId) {
      query = query.eq('business_id', callerBusinessId)
    }
    if (scheduledBackendRun) {
      query = query.eq('business_id', body.business_id).eq('trigger_type', 'schedule')
    }

    const { data: automations, error: autoError } = await query

    if (autoError) {
      console.error('Error fetching automations:', autoError)
      return new Response(
        JSON.stringify({ error: 'Failed to fetch automations' }),
        { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    if (!automations || automations.length === 0) {
      return new Response(
        JSON.stringify({ message: 'No automations found for this trigger', executed: 0 }),
        { status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    // Claim the shared automation/event key before any side effect. SQL and
    // Edge execution paths use the same unique ledger, so duplicate delivery
    // cannot execute the same automation twice.
    const results = await Promise.allSettled(
      automations.map(async (automation: Automation) => {
        const startTime = Date.now()
        const nowIso = new Date().toISOString()
        const eventKey = typeof executionPayload.event_key === 'string'
          ? executionPayload.event_key.trim()
          : ''
        let runId: string | null = null
        let retryCount = 0
        let maxRetries = 3
        let status: 'success' | 'failed' | 'skipped' = 'success'
        let errorMessage: string | null = null

        try {
          const { data: insertedRun, error: insertError } = await supabase
            .from('automation_runs')
            .insert({
              automation_id: automation.id,
              trigger_event: { trigger, payload: executionPayload },
              status: 'running',
              idempotency_key: eventKey || null,
              last_attempted_at: nowIso,
            })
            .select('id')
            .maybeSingle()

          if (insertError?.code === '23505' && eventKey) {
            const { data: existingRun, error: existingError } = await supabase
              .from('automation_runs')
              .select('id,status,retry_count,max_retries,dead_lettered,next_retry_at,last_attempted_at')
              .eq('automation_id', automation.id)
              .eq('idempotency_key', eventKey)
              .maybeSingle()
            if (existingError) throw existingError
            if (!existingRun) throw insertError

            retryCount = existingRun.retry_count ?? 0
            maxRetries = existingRun.max_retries ?? 3
            const retryDue = !existingRun.next_retry_at
              || new Date(existingRun.next_retry_at).getTime() <= Date.now()
            const retryableFailure = existingRun.status === 'failed'
              && !existingRun.dead_lettered
              && retryCount < maxRetries
              && retryDue
            const staleRunning = existingRun.status === 'running'
              && (!existingRun.last_attempted_at
                || new Date(existingRun.last_attempted_at).getTime() < Date.now() - 15 * 60 * 1000)

            if (!retryableFailure && !staleRunning) {
              return { automation_id: automation.id, status: 'skipped', error: 'Duplicate event already claimed or completed' }
            }

            let claimQuery = supabase
              .from('automation_runs')
              .update({
                status: 'running',
                error_message: null,
                next_retry_at: null,
                last_attempted_at: nowIso,
              })
              .eq('id', existingRun.id)
              .eq('status', existingRun.status)
            claimQuery = existingRun.last_attempted_at
              ? claimQuery.eq('last_attempted_at', existingRun.last_attempted_at)
              : claimQuery.is('last_attempted_at', null)
            const { data: claimedRun, error: claimError } = await claimQuery.select('id').maybeSingle()
            if (claimError) throw claimError
            if (!claimedRun) {
              return { automation_id: automation.id, status: 'skipped', error: 'Duplicate event is already being processed' }
            }
            runId = claimedRun.id
          } else if (insertError) {
            throw insertError
          } else {
            runId = insertedRun?.id ?? null
          }

          if (!runId) throw new Error('Unable to claim automation run')

          switch (automation.action_type) {
            case 'send_notification':
              await executeSendNotification(supabase, automation, executionPayload)
              break
            case 'create_task':
              await executeCreateTask(supabase, automation, executionPayload)
              break
            case 'post_to_chat':
              await executePostToChat(supabase, automation, executionPayload)
              break
            case 'award_merit':
              await executeAwardMerit(supabase, automation, executionPayload)
              break
            case 'add_to_cashflow':
              await executeAddToCashflow(supabase, automation, executionPayload)
              break
            case 'update_deal':
              await executeUpdateDeal(supabase, automation, executionPayload)
              break
            default:
              status = 'skipped'
              errorMessage = `Unknown action type: ${automation.action_type}`
          }

          const duration = Date.now() - startTime
          const { error: completeError } = await supabase
            .from('automation_runs')
            .update({
              status,
              error_message: errorMessage,
              duration_ms: duration,
              executed_at: new Date().toISOString(),
              last_attempted_at: new Date().toISOString(),
              next_retry_at: null,
            })
            .eq('id', runId)
          if (completeError) throw completeError

          if (status === 'success') {
            await Promise.resolve(supabase.rpc('increment_automation_stats', {
              auto_id: automation.id,
              run_duration: duration,
            })).catch(() => {
              supabase.from('automations').update({
                run_count: (automation.run_count ?? 0) + 1,
                last_run_at: new Date().toISOString(),
                last_run_status: 'success',
              }).eq('id', automation.id)
            })
          }

          return { automation_id: automation.id, status, error: errorMessage }
        } catch (error) {
          const duration = Date.now() - startTime
          const errorMsg = error instanceof Error ? error.message : 'Unknown error'

          if (runId) {
            const nextRetryCount = retryCount + 1
            const deadLettered = nextRetryCount >= maxRetries
            const delaySeconds = nextRetryCount === 1 ? 30 : nextRetryCount === 2 ? 120 : 480
            await supabase.from('automation_runs').update({
              status: 'failed',
              error_message: errorMsg,
              duration_ms: duration,
              retry_count: nextRetryCount,
              dead_lettered: deadLettered,
              next_retry_at: deadLettered ? null : new Date(Date.now() + delaySeconds * 1000).toISOString(),
              last_attempted_at: new Date().toISOString(),
            }).eq('id', runId)
            await supabase.from('automations').update({
              last_run_at: new Date().toISOString(),
              last_run_status: 'failed',
            }).eq('id', automation.id)
          }

          return { automation_id: automation.id, status: 'failed', error: errorMsg }
        }
      })
    )

    const fulfilledResults = results.flatMap(r => r.status === 'fulfilled' ? [r.value] : [])
    const successful = fulfilledResults.filter(r => r.status === 'success').length
    const failed = fulfilledResults.filter(r => r.status === 'failed').length + results.filter(r => r.status === 'rejected').length
    const skipped = fulfilledResults.filter(r => r.status === 'skipped').length

    return new Response(
      JSON.stringify({
        message: `Processed ${results.length} automations`,
        successful,
        failed,
        skipped,
        results,
      }),
      { status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
    )

  } catch (error) {
    console.error('Automation execution error:', error)
    return new Response(
      JSON.stringify({ error: error instanceof Error ? error.message : 'Unknown error' }),
      { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
    )
  }
})

// Resolve recipient IDs inside the automation tenant and return canonical
// staff/auth identities. NULL legacy activity flags remain active by contract.
// Resolve the automation creator as an active staff member of the same tenant.
// A nullable creator remains nullable for actions whose schema permits it; a
// stale, inactive, or cross-business creator is never written as attribution.
async function resolveAutomationCreator(
  supabase: SupabaseClient,
  automation: Automation,
): Promise<string | null> {
  if (!automation.created_by) return null
  const { data, error } = await supabase
    .from('staff')
    .select('id')
    .eq('id', automation.created_by)
    .eq('business_id', automation.business_id)
    .not('active', 'is', false)
    .not('is_active', 'is', false)
    .maybeSingle()
  if (error) throw new Error('Unable to verify automation creator')
  if (!data?.id) throw new Error('Automation creator must be an active staff member of the automation business')
  return data.id
}

async function resolveActiveAutomationRecipient(
  supabase: SupabaseClient,
  businessId: string,
  identifier: string,
) {
  // IS NOT FALSE preserves legacy NULL flags while excluding explicit false.
  // Separate PostgREST .or() parameters are not a reliable conjunction.
  const activeStaff = (query: any) => query
    .eq('business_id', businessId)
    .not('active', 'is', false)
    .not('is_active', 'is', false)

  const { data: byStaffId, error: staffIdError } = await activeStaff(
    supabase.from('staff').select('id,user_id').eq('id', identifier)
  ).maybeSingle()
  if (staffIdError) throw new Error('Unable to resolve automation recipient')
  if (byStaffId) return byStaffId

  const { data: byUserId, error: userIdError } = await activeStaff(
    supabase.from('staff').select('id,user_id').eq('user_id', identifier)
  ).maybeSingle()
  if (userIdError) throw new Error('Unable to resolve automation recipient')
  return byUserId
}

// ACTION HANDLERS

async function executeSendNotification(
  supabase: SupabaseClient,
  automation: Automation,
  payload: Record<string, unknown>
) {
  const { title, message, user_id } = automation.action_config as {
    title?: string
    message?: string
    user_id?: string
  }

  // Generate notification content based on trigger
  const notificationTitle = interpolate(title || getDefaultNotificationTitle(automation.trigger_type, payload), payload)
  const notificationMessage = interpolate(message || getDefaultNotificationMessage(automation.trigger_type, payload), payload)

  // Get user from payload or use specified user
  const targetUserId = user_id || (payload.user_id as string) || (payload.staff_id as string)

  if (!targetUserId) {
    throw new Error('No target user specified for notification')
  }

  const recipient = await resolveActiveAutomationRecipient(supabase, automation.business_id, targetUserId)
  if (!recipient?.user_id) throw new Error('Notification recipient must be an active staff member of the automation business')

  const { error } = await supabase.from('notifications').insert({
    user_id: recipient.user_id,
    business_id: automation.business_id,
    title: notificationTitle,
    message: notificationMessage,
    type: 'automation',
    related_id: payload.deal_id || payload.task_id || payload.id,
    related_type: getRelatedType(automation.trigger_type),
    read: false,
  })
  if (error) throw error
}

async function executeCreateTask(
  supabase: SupabaseClient,
  automation: Automation,
  payload: Record<string, unknown>
) {
  const config = automation.action_config as {
    title?: string
    description?: string
    assignee_id?: string
    due_date?: string
    priority?: string
  }

  const taskTitle = interpolate(config.title || `Follow up from ${getDefaultNotificationTitle(automation.trigger_type, payload)}`, payload)
  const taskDescription = interpolate(config.description || getDefaultNotificationMessage(automation.trigger_type, payload), payload)

  const requestedAssignee = config.assignee_id || (payload.assignee_id as string) || (payload.assigned_to as string) || null
  let assigneeId: string | null = null
  if (requestedAssignee) {
    const assignee = await resolveActiveAutomationRecipient(supabase, automation.business_id, requestedAssignee)
    if (!assignee) throw new Error('Task assignee must be an active staff member of the automation business')
    assigneeId = assignee.id
  }

  const creatorId = await resolveAutomationCreator(supabase, automation)
  const { error } = await supabase.from('tasks').insert({
    business_id: automation.business_id,
    title: taskTitle,
    description: taskDescription,
    assignee_id: assigneeId,
    due_date: config.due_date || getDefaultDueDate(automation.trigger_type),
    priority: config.priority || 'medium',
    status: 'todo',
    created_by: creatorId,
  })
  if (error) throw error
}

async function executePostToChat(
  supabase: SupabaseClient,
  automation: Automation,
  payload: Record<string, unknown>
) {
  const config = automation.action_config as {
    channel_id?: string
    message?: string
  }

  const message = interpolate(config.message || getDefaultNotificationMessage(automation.trigger_type, payload), payload)
  const channelId = config.channel_id || (payload.channel_id as string)
  if (!channelId) throw new Error('No target channel for chat action')
  const creatorId = await resolveAutomationCreator(supabase, automation)
  if (!creatorId) throw new Error('Chat automation requires an active creator in the automation business')
  const { data: channel } = await supabase.from('channels').select('id').eq('id', channelId).eq('business_id', automation.business_id).maybeSingle()
  if (!channel) throw new Error('Chat channel must belong to the automation business')
  const { data: membership, error: membershipError } = await supabase.from('channel_members').select('staff_id').eq('channel_id', channelId).eq('staff_id', creatorId).maybeSingle()
  if (membershipError) throw new Error('Unable to verify automation creator channel membership')
  if (!membership) throw new Error('Automation owner is not a member of the selected channel')
  const { error } = await supabase.from('messages').insert({
    channel_id: channelId,
    sender_id: creatorId,
    content: `[🤖 Automation] ${message}`,
    message_type: 'text',
  })
  if (error) throw error
}

async function executeAwardMerit(
  supabase: SupabaseClient,
  automation: Automation,
  payload: Record<string, unknown>
) {
  const config = automation.action_config as {
    points?: number
    reason?: string
  }

  const targetStaffId = payload.staff_id as string | undefined
  const targetUserId = payload.user_id as string | undefined
  if (!targetStaffId && !targetUserId) throw new Error('No target user for merit award')
  const recipient = await resolveActiveAutomationRecipient(
    supabase,
    automation.business_id,
    targetStaffId || targetUserId!,
  )
  if (!recipient?.id || !recipient.user_id) throw new Error('Merit recipient must be an active staff member of the automation business')

  // merit_entries is the canonical staff-linked ledger used by the HR UI.
  const creatorId = await resolveAutomationCreator(supabase, automation)
  const { error } = await supabase.from('merit_entries').insert({
    staff_id: recipient.id,
    business_id: automation.business_id,
    points: config.points || 10,
    reason: interpolate(config.reason || getDefaultNotificationTitle(automation.trigger_type, payload), payload),
    awarded_by: creatorId,
  })
  if (error) throw error
}

async function executeAddToCashflow(
  supabase: SupabaseClient,
  automation: Automation,
  payload: Record<string, unknown>
) {
  const config = automation.action_config as { type?: string; category?: string; amount?: number; description?: string }
  const direction = config.type
  if (direction !== 'income' && direction !== 'expense') throw new Error('Cashflow action requires income or expense')
  const amount = Number(config.amount ?? payload.amount ?? payload.value ?? 0)
  if (!Number.isFinite(amount) || amount <= 0) throw new Error('Cashflow action requires a positive amount')
  const eventKey = typeof payload.event_key === 'string' ? payload.event_key.trim() : ''
  if (!eventKey || eventKey.length > 200) {
    throw new Error('Cashflow automation requires a stable event key')
  }
  const creatorId = await resolveAutomationCreator(supabase, automation)
  const { error } = await supabase.from('cashflow_entries').upsert({
    business_id: automation.business_id,
    type: direction,
    category: config.category || 'Automation',
    amount,
    description: interpolate(config.description || getDefaultNotificationMessage(automation.trigger_type, payload), payload),
    date: new Date().toISOString().slice(0, 10),
    reference_id: (payload.id || payload.deal_id || payload.invoice_id || null) as string | null,
    staff_id: creatorId,
    source_automation_id: automation.id,
    source_event_key: eventKey,
  }, { onConflict: 'source_automation_id,source_event_key', ignoreDuplicates: true })
  if (error) throw error
}

async function executeUpdateDeal(
  supabase: SupabaseClient,
  automation: Automation,
  payload: Record<string, unknown>
) {
  const config = automation.action_config as {
    stage?: string
    notes?: string
    value_change?: number
  }

  const dealId = payload.deal_id as string
  const eventKey = typeof payload.event_key === 'string' ? payload.event_key.trim() : ''
  if (!dealId) throw new Error('No deal ID in payload')
  if (!eventKey) throw new Error('Deal update automation requires a stable event key')

  const { error } = await supabase.rpc('apply_automation_deal_update', {
    p_automation_id: automation.id,
    p_business_id: automation.business_id,
    p_deal_id: dealId,
    p_event_key: eventKey,
    p_stage: config.stage ?? null,
    p_notes: config.notes ? interpolate(config.notes, payload) : null,
    p_value_change: config.value_change ?? null,
  })
  if (error) throw error
}

// HELPERS

function interpolate(template: string, payload: Record<string, unknown>): string {
  return template.replace(/\\{\\{\\s*([a-zA-Z0-9_.-]+)\\s*\\}\\}/g, (_match, key) => {
    const value = (String(key).split('.') as string[]).reduce<unknown>((current: unknown, part: string) => {
      if (current && typeof current === 'object') return (current as Record<string, unknown>)[part]
      return undefined
    }, payload)
    return value == null ? '' : String(value)
  })
}

function getDefaultNotificationTitle(trigger: string, payload: Record<string, unknown>): string {
  const titles: Record<string, string> = {
    deal_won: '🎉 Deal Won!',
    deal_lost: '😔 Deal Lost',
    deal_created: '📋 New Deal Created',
    deal_stage_changed: '🔄 Deal Stage Changed',
    invoice_paid: '💰 Invoice Paid',
    invoice_created: '📄 New Invoice Created',
    invoice_overdue: '⚠️ Invoice Overdue',
    task_completed: '✅ Task Completed',
    task_created: '✨ New Task Created',
    task_due_soon: '⏰ Task Due Soon',
    staff_joined: '👋 New Team Member',
    leave_approved: '🏖️ Leave Approved',
    product_low_stock: '⚠️ Low Stock Alert',
  }
  return titles[trigger] || 'Automation Notification'
}

function getDefaultNotificationMessage(trigger: string, payload: Record<string, unknown>): string {
  const dealTitle = payload.title || payload.deal_title || 'a deal'
  const invoiceNumber = payload.invoice_number || 'an invoice'
  const taskTitle = payload.title || payload.task_title || 'a task'
  const staffName = payload.full_name || payload.name || 'a team member'

  const messages: Record<string, string> = {
    deal_won: `Congratulations! ${dealTitle} has been won!`,
    deal_lost: `${dealTitle} was marked as lost.`,
    deal_created: `A new deal "${dealTitle}" has been created.`,
    deal_stage_changed: `${dealTitle} has moved to a new stage.`,
    invoice_paid: `${invoiceNumber} has been paid!`,
    invoice_created: `New invoice ${invoiceNumber} has been created.`,
    invoice_overdue: `${invoiceNumber} is now overdue.`,
    task_completed: `"${taskTitle}" has been marked as complete.`,
    task_created: `New task "${taskTitle}" has been assigned.`,
    task_due_soon: `"${taskTitle}" is due soon!`,
    staff_joined: `${staffName} has joined the team!`,
    leave_approved: 'A leave request has been approved.',
    product_low_stock: 'A product is running low on stock.',
  }
  return messages[trigger] || 'An automation has been triggered.'
}

function getRelatedType(trigger: string): string {
  if (trigger.startsWith('deal')) return 'deal'
  if (trigger.startsWith('invoice')) return 'invoice'
  if (trigger.startsWith('task')) return 'task'
  if (trigger.startsWith('staff') || trigger.startsWith('leave')) return 'staff'
  return 'general'
}

function getDefaultDueDate(trigger: string): string {
  const date = new Date()
  
  switch (trigger) {
    case 'task_due_soon':
      date.setDate(date.getDate() + 1)
      break
    case 'invoice_overdue':
      date.setDate(date.getDate() + 7)
      break
    default:
      date.setDate(date.getDate() + 3)
  }
  
  return date.toISOString().split('T')[0]
}
