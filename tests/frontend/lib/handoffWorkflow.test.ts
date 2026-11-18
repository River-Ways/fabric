import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..')
const page = readFileSync(resolve(root, 'src/pages/Handoffs.tsx'), 'utf8')
const app = readFileSync(resolve(root, 'src/App.tsx'), 'utf8')
const shell = readFileSync(resolve(root, 'src/components/Shell.tsx'), 'utf8')
const notificationBell = readFileSync(resolve(root, 'src/components/NotificationBell.tsx'), 'utf8')
const participantGuard = readFileSync(resolve(root, 'supabase/migrations/zzzzzzzzzzzzzzzzzzzzzz_handoff_participant_tenant_guard.sql'), 'utf8')
const migration = readFileSync(
  resolve(root, 'supabase/migrations/zzzzzzzzzzzzzzzzz_handoff_authorization_closure.sql'),
  'utf8',
)

describe('Handoffs use the existing tenant-scoped lifecycle', () => {
  it('loads handoffs and recipients only from the restored selected business', () => {
    expect(page).toContain('activeStaff.business_id !== requestBusiness')
    expect(page).toContain(".from('handoffs')")
    expect(page).toContain(".eq('business_id', requestBusiness)")
    expect(page).toContain(".from('staff')")
    expect(page).toContain(".eq('business_id', requestBusiness)")
    expect(page).toContain('workspaceRef.current !== requestBusiness')
  })

  it('creates handoffs as the signed-in active staff member, not an arbitrary sender', () => {
    expect(page).toContain('from_staff_id: activeStaff.id')
    expect(page).toContain('to_staff_id: recipient')
    expect(page).toContain("status: 'handed_off'")
    expect(page).toContain("!recipient || recipient === activeStaff.id || !context.trim()")
  })

  it('uses compare-and-set status updates and limits actions to participants', () => {
    expect(page).toContain(".eq('status', handoff.status)")
    expect(page).toContain("handoff.to_staff_id === activeStaff.id && handoff.status === 'handed_off'")
    expect(page).toContain("handoff.from_staff_id === activeStaff.id && handoff.status === 'declined'")
    expect(page).toContain("handoff.status === 'accepted'")
  })

  it('keeps the page reachable through the app route and Operations navigation', () => {
    expect(app).toContain("const Handoffs = lazy(() => import('./pages/Handoffs'))")
    expect(app).toContain('<Route path="handoffs" element={mg(\'tasks\', <Handoffs />)} />')
    expect(shell).toContain("{ to: '/app/handoffs', label: 'Handoffs', icon: ArrowLeftRight, toolKey: 'tasks' }")
  })

  it('relies on the existing database participant/dispatch authorization and lifecycle guard', () => {
    expect(migration).toContain('public.can_manage_handoff')
    expect(migration).toContain('CREATE POLICY handoffs_insert')
    expect(migration).toContain('CREATE POLICY handoffs_update')
    expect(migration).toContain('CREATE POLICY handoffs_delete')
    expect(migration).toContain("OLD.status = 'declined'   AND NEW.status = 'handed_off'")
  })

  it('enforces same-business participants and sends visible in-app lifecycle alerts', () => {
    expect(participantGuard).toContain('s.business_id = NEW.business_id')
    expect(participantGuard).toContain('s.active IS NOT FALSE')
    expect(participantGuard).toContain('s.is_active IS NOT FALSE')
    expect(participantGuard).toContain('trg_handoff_participant_business')
    expect(participantGuard).toContain('trg_notify_handoff_participants')
    expect(participantGuard).toContain("'social', 'in_app', 'handoff', NEW.id")
    expect(notificationBell).toContain('handoff: ArrowLeftRight')
    expect(notificationBell).toContain('handoff: 48')
  })
})
