import { isSupabaseConfigured } from '../lib/supabase'

/**
 * A build without VITE_SUPABASE_URL / VITE_SUPABASE_ANON_KEY still compiles and
 * still renders a complete sign-in form — it simply cannot reach a database. The
 * user sees "Invalid login credentials" and assumes their password is wrong.
 *
 * This surface says what is actually true, so a misconfigured deployment is
 * diagnosed in seconds instead of being mistaken for a broken account. It
 * renders nothing in a correctly configured build.
 */
export default function DeploymentNotConfigured({ surface }: { surface: string }) {
  if (isSupabaseConfigured) return null

  return (
    <div
      role="alert"
      data-testid="deployment-not-configured"
      className="rounded-xl px-4 py-3 mb-4 text-sm"
      style={{
        color: 'var(--av-danger)',
        backgroundColor: 'var(--av-danger-soft)',
        border: '1px solid var(--av-danger)',
      }}
    >
      <p className="font-semibold">This deployment is not connected to its backend.</p>
      <p className="mt-1" style={{ color: 'var(--av-text)' }}>
        {surface} cannot work until the operator sets{' '}
        <code>VITE_SUPABASE_URL</code> and <code>VITE_SUPABASE_ANON_KEY</code> for the build and
        redeploys. Nothing you enter here is stored, and no password is being rejected.
      </p>
    </div>
  )
}
