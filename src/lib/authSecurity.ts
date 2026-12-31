// AUTH SECURITY — security-event logging only.
//
// Authentication throttling is enforced by Supabase Auth's native endpoint.
// The custom auth_rate_limits RPCs are service_role-only by design and must
// never be called from the browser. Keep this module limited to best-effort
// audit logging; never fail open or imply that a client-side rate check ran.

import { supabase } from './supabase'

export function logSecurityEvent(
  eventType: string,
  email: string | null,
  success: boolean,
  metadata: Record<string, unknown> = {},
): void {
  supabase
    .rpc('log_security_event', {
      p_event_type: eventType,
      p_email: email,
      p_metadata: metadata,
      p_success: success,
    })
    .then(() => {}, () => {})
}
