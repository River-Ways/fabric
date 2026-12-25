import type { SarahSpecialist } from './sarah-specialists.ts'
import type { SarahRisk } from './sarah-orchestrator.ts'
import { CHROME_PRODUCT_REVIEW_SKILL } from './chrome-product-review.ts'

export type SarahSkill = {
  slug: string
  specialist: SarahSpecialist
  objective: string
  risk: SarahRisk
  approvalRequired: boolean
  verification: string
  allowedTools: string[]
}

const BUILTIN_SKILLS: SarahSkill[] = [
  { slug:'business-briefing', specialist:'business-intelligence', objective:'Produce a current evidence-backed business briefing.', risk:'low', approvalRequired:false, verification:'At least two authoritative evidence points or an explicit limitation.', allowedTools:[] },
  { slug:'cash-review', specialist:'finance', objective:'Review cash, payments, invoices and financial signals.', risk:'low', approvalRequired:false, verification:'Financial values must come from authorized first-party records.', allowedTools:[] },
  { slug:'pipeline-review', specialist:'sales', objective:'Review sales pipeline and commercial signals.', risk:'low', approvalRequired:false, verification:'Pipeline evidence must reference authorized deal/lead records.', allowedTools:['update_deal'] },
  { slug:'customer-review', specialist:'crm', objective:'Review customer and relationship signals.', risk:'low', approvalRequired:false, verification:'Relationship findings require authorized CRM records.', allowedTools:['send_notification'] },
  { slug:'support-review', specialist:'customer-service', objective:'Review support requests and coordinate internal follow-up.', risk:'low', approvalRequired:false, verification:'Support actions must target active members of the selected business.', allowedTools:['create_task','send_notification'] },
  { slug:'workforce-review', specialist:'hr', objective:'Review workforce and people signals.', risk:'low', approvalRequired:false, verification:'People findings require authorized HR records.', allowedTools:[] },
  { slug:'operations-review', specialist:'operations', objective:'Review execution, projects and tasks.', risk:'low', approvalRequired:false, verification:'Execution findings require task/project evidence.', allowedTools:['create_task','send_notification'] },
  { slug:'campaign-review', specialist:'marketing', objective:'Review acquisition and marketing signals.', risk:'low', approvalRequired:false, verification:'Marketing findings require first-party attribution evidence.', allowedTools:['create_task','send_notification'] },
  { slug:'meeting-review', specialist:'meetings', objective:'Review meetings, transcripts and follow-up signals.', risk:'low', approvalRequired:false, verification:'Meeting findings require meeting evidence.', allowedTools:['create_task','send_notification'] },
  { slug:CHROME_PRODUCT_REVIEW_SKILL.slug, specialist:'platform', objective:CHROME_PRODUCT_REVIEW_SKILL.objective, risk:CHROME_PRODUCT_REVIEW_SKILL.risk, approvalRequired:CHROME_PRODUCT_REVIEW_SKILL.approvalRequired, verification:CHROME_PRODUCT_REVIEW_SKILL.verification, allowedTools:[] },
]

export function routeSarahSkill(specialist: SarahSpecialist, question: string): SarahSkill {
  const q = question.toLowerCase()
  if (specialist === 'platform' && /ui review|user interface|interface review|imagery|product image|product imagery|visual review|visual regression|responsive review|accessibility review|browser review|chrome review|screenshot review/.test(q)) return BUILTIN_SKILLS.find(s => s.slug === 'chrome-product-review')!
  if (specialist === 'finance' && /cash|invoice|payment|revenue|profit|expense/.test(q)) return BUILTIN_SKILLS.find(s => s.slug === 'cash-review')!
  if (specialist === 'sales') return BUILTIN_SKILLS.find(s => s.slug === 'pipeline-review')!
  if (specialist === 'crm') return BUILTIN_SKILLS.find(s => s.slug === 'customer-review')!
  if (specialist === 'customer-service') return BUILTIN_SKILLS.find(s => s.slug === 'support-review')!
  if (specialist === 'hr') return BUILTIN_SKILLS.find(s => s.slug === 'workforce-review')!
  if (specialist === 'operations') return BUILTIN_SKILLS.find(s => s.slug === 'operations-review')!
  if (specialist === 'marketing') return BUILTIN_SKILLS.find(s => s.slug === 'campaign-review')!
  if (specialist === 'meetings') return BUILTIN_SKILLS.find(s => s.slug === 'meeting-review')!
  return BUILTIN_SKILLS.find(s => s.slug === 'business-briefing')!
}

export async function resolveSarahSkill(client: any, businessId: string, specialist: SarahSpecialist, question: string): Promise<SarahSkill> {
  const builtin = routeSarahSkill(specialist, question)
  const { data } = await client.from('ai_skill_definitions').select('slug,name,objective,risk_class,approval_required,verification_rule,allowed_tools').eq('business_id', businessId).eq('slug', builtin.slug).eq('is_active', true).order('version', { ascending: false }).limit(1).maybeSingle()
  if (!data) return builtin
  return { slug:data.slug, specialist, objective:data.objective, risk:data.risk_class as SarahRisk, approvalRequired:Boolean(data.approval_required), verification:data.verification_rule, allowedTools:Array.isArray(data.allowed_tools) ? data.allowed_tools.filter((tool: unknown) => ['create_task','send_notification','update_deal'].includes(String(tool))) : [] }
}
