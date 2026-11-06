import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

function constantTimeEqual(left: string, right: string): boolean {
  if (!left || left.length !== right.length) return false
  let difference = 0
  for (let index = 0; index < left.length; index++) difference |= left.charCodeAt(index) ^ right.charCodeAt(index)
  return difference === 0
}

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } })

Deno.serve(async (req) => {
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405)

  const url = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  const expectedSecret = Deno.env.get('SOCIAL_PUBLISH_CRON_SECRET') || ''
  const suppliedSecret = req.headers.get('x-social-cron-secret') || ''
  if (!url || !serviceKey) return json({ error: 'Server configuration incomplete' }, 500)
  if (expectedSecret.length < 32 || !constantTimeEqual(suppliedSecret, expectedSecret)) {
    return json({ error: 'Unauthorized' }, 401)
  }

  const admin = createClient(url, serviceKey)
  const { data: duePosts, error: dueError } = await admin.from('social_posts')
    .select('id,business_id')
    .eq('status', 'scheduled')
    .lte('scheduled_at', new Date().toISOString())
    .order('scheduled_at', { ascending: true })
    .limit(25)
  if (dueError) return json({ error: 'Unable to load due social posts' }, 500)

  let published = 0
  let failed = 0
  let reviewRequired = 0
  let deferred = 0

  for (const post of duePosts || []) {
    try {
      const response = await fetch(`${url}/functions/v1/social-publish`, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${serviceKey}`,
          'Content-Type': 'application/json',
          'x-social-cron-secret': expectedSecret,
        },
        body: JSON.stringify({ postId: post.id }),
      })
      const result = await response.json().catch(() => ({})) as { status?: string; error?: string }

      if (result.status === 'published') {
        published++
        continue
      }
      if (result.status === 'review_required') {
        reviewRequired++
        continue
      }

      const { data: current } = await admin.from('social_posts')
        .select('status')
        .eq('id', post.id)
        .eq('business_id', post.business_id)
        .maybeSingle()

      // Only convert a still-scheduled post to failed for a definite pre-send
      // configuration/validation rejection. Never overwrite publishing or
      // review_required: either may represent a provider side effect in flight.
      if (current?.status === 'scheduled' && response.status >= 400) {
        await admin.from('social_posts').update({
          status: 'failed',
          publish_error: (result.error || 'Scheduled publishing was rejected before provider delivery').slice(0, 240),
        }).eq('id', post.id).eq('business_id', post.business_id).eq('status', 'scheduled')
        failed++
      } else if (current?.status === 'publishing' && response.status >= 500) {
        await admin.from('social_posts').update({
          status: 'review_required',
          publish_error: 'The publisher stopped after claiming this post. Reconcile the provider account before retrying.',
        }).eq('id', post.id).eq('business_id', post.business_id).eq('status', 'publishing')
        reviewRequired++
      } else {
        deferred++
      }
    } catch {
      // A lost worker response is not proof the provider rejected the post.
      // Leave the post in its current state for safe reconciliation.
      deferred++
    }
  }

  return json({
    checked: duePosts?.length || 0,
    published,
    failed,
    reviewRequired,
    deferred,
  })
})
