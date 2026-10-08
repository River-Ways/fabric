/**
 * Role vocabulary for the authenticated home.
 *
 * This module owns two things the rest of the app imports:
 *   • `CardKind` — the vocabulary of home signals. `functionHome.ts` composes
 *     these into a per-function home config.
 *   • `roleLabel` — the plain-language name for a DB role, used wherever a
 *     person is described to a human.
 *
 * It deliberately does NOT own a role→home map. The home is composed from
 * FUNCTION × SENIORITY (`functionHome.ts`), because the five DB roles express
 * only seniority: a "Marketing Manager" and a "Finance Manager" share the role
 * `manager` but need different windows. A second role→cards map here would be a
 * competing source of truth for what the home shows.
 *
 * SECURITY: role personalization is UX ONLY. It NEVER grants access. RLS and
 * backend authorization remain the final authority — a marketing user's home
 * emphasizes marketing signals, but they cannot read finance rows RLS denies.
 */
import type { Role } from './permissions'

/** The reusable signal kinds composed into a function home. */
export type CardKind =
  | 'state'            // Business State (classify_business_state)
  | 'next_best_action' // Next Best Action (next_best_action)
  | 'pulse'            // Business Pulse / health dimensions (current_business_health)
  | 'revenue'          // Revenue metric (governed kpi)
  | 'cash'             // Cash / receivables (governed kpi + overdue)
  | 'profit'           // Profitability / margin (ebitda)
  | 'pipeline'         // Sales pipeline (deals)
  | 'opportunities'    // Detected opportunities (recommendations)
  | 'risks'            // Risks / leakage (leakage detection + business_risks)
  | 'operations'       // Operational health (bottlenecks / tasks)
  | 'people'           // People health (headcount / attendance)
  | 'customers'        // Customer / CRM health
  | 'value_ledger'     // Avenize value created (business_value_ledger)
  | 'diagnoses'        // Cross-module diagnosis (diagnose_business)
  // ── Function-specific kinds — backed by REAL tables ──
  | 'campaign_performance' // email_campaigns: active/sent, recipients, performance
  | 'lead_quality'         // leads: new/qualified/converted funnel + stagnation
  | 'receivables'          // invoices: unpaid/overdue aging + collection risk
  | 'attendance'           // attendance_records: present/absent/late today
  | 'leave_balance'        // leave_requests: pending approvals + upcoming leave
  | 'project_delivery'     // projects: active/done/on_hold + deadlines
  | 'workload'             // tasks + projects: capacity / overload signal

/** The plain-language name for a DB role. */
export function roleLabel(role: Role | null | undefined): string {
  switch (role) {
    case 'owner': return 'Owner'
    case 'admin': return 'Administrator'
    case 'manager': return 'Manager'
    case 'team_lead': return 'Team Lead'
    case 'staff': return 'Team'
    default: return ''
  }
}
