import type { SupabaseClient } from 'https://esm.sh/@supabase/supabase-js@2'
import type { SarahSpecialist } from './sarah-specialists.ts'

export type SarahEvidence = {
  source: string
  metric: string
  value: unknown
  observedAt: string
  recordIds?: string[]
  confidence: 'high' | 'medium' | 'low'
  uncertainty?: string
}

export type SarahSpecialistResult = {
  specialist: SarahSpecialist
  objective: string
  findings: string[]
  evidence: SarahEvidence[]
  limitations: string[]
  verified: boolean
}

type Context = { businessId: string; objective: string }
type QueryResult<T> = { data: T[] | null; error: { message: string } | null }

const now = () => new Date().toISOString()
const ids = (rows: Array<{ id?: string }> | null) => (rows ?? []).map(r => r.id).filter(Boolean) as string[]
const money = (rows: Array<{ total?: number | string | null; amount?: number | string | null; value?: number | string | null }>) => rows.reduce((sum, row) => sum + Number(row.total ?? row.amount ?? row.value ?? 0), 0)

async function read<T>(client: SupabaseClient, table: string, businessId: string, columns: string, limit = 100): Promise<QueryResult<T>> {
  return await client.from(table).select(columns).eq('business_id', businessId).order('created_at', { ascending: false }).limit(limit) as QueryResult<T>
}

// PostgREST builders are thenables that resolve to { data, error }. Their
// generated types do not overlap enough for a direct cast, so normalize
// through unknown instead of asserting against the builder itself.
function asQueryResult<T>(builder: PromiseLike<unknown>): Promise<QueryResult<T>> {
  return Promise.resolve(builder) as unknown as Promise<QueryResult<T>>
}

function unavailable(specialist: SarahSpecialist, objective: string, source: string, error: string): SarahSpecialistResult {
  return {
    specialist, objective, findings: [], evidence: [],
    limitations: [`${source} could not be read: ${error}`], verified: false,
  }
}

export async function runSarahSpecialist(client: SupabaseClient, specialist: SarahSpecialist, ctx: Context): Promise<SarahSpecialistResult> {
  const { businessId, objective } = ctx
  try {
    switch (specialist) {
      case 'finance': {
        const [payments, invoices, subscriptions] = await Promise.all([
          read<{ id:string; amount:number|string|null; status:string|null; date:string|null }>(client, 'payments', businessId, 'id,amount,status,date,created_at', 100),
          read<{ id:string; total:number|string|null; amount_paid:number|string|null; balance:number|string|null; status:string|null; due_date:string|null }>(client, 'invoices', businessId, 'id,total,amount_paid,balance,status,due_date,created_at', 100),
          read<{ id:string; amount_cents:number|null; status:string|null; paid_at:string|null }>(client, 'subscription_payments', businessId, 'id,amount_cents,status,paid_at,created_at', 100),
        ])
        const evidence: SarahEvidence[] = []
        if (!payments.error) evidence.push({ source:'payments', metric:'recent payment count', value:payments.data?.length ?? 0, observedAt:now(), recordIds:ids(payments.data), confidence:'high' })
        if (!invoices.error) {
          const outstanding = (invoices.data ?? []).reduce((sum, r) => sum + Number(r.balance ?? 0), 0)
          evidence.push({ source:'invoices', metric:'recent invoice count', value:invoices.data?.length ?? 0, observedAt:now(), recordIds:ids(invoices.data), confidence:'high' })
          evidence.push({ source:'invoices', metric:'outstanding invoice balance in returned records', value:outstanding, observedAt:now(), recordIds:ids(invoices.data), confidence:'high', uncertainty:'This is limited to the most recent 100 invoices.' })
        }
        if (!subscriptions.error) evidence.push({ source:'subscription_payments', metric:'recent subscription payment amount', value:(subscriptions.data ?? []).reduce((s,r)=>s+Number(r.amount_cents ?? 0)/100,0), observedAt:now(), recordIds:ids(subscriptions.data), confidence:'high', uncertainty:'Amount is converted from stored cents and limited to the most recent 100 records.' })
        const limitations = [payments, invoices, subscriptions].filter(r=>r.error).map(r=>r.error!.message)
        return { specialist, objective, findings:[`Finance read completed for the authorized business scope. Returned ${evidence.length} evidence points.`], evidence, limitations, verified:evidence.length>0 && limitations.length===0 }
      }
      case 'sales': {
        const [leads,deals,quotes] = await Promise.all([
          read<{id:string;status:string|null;source:string|null}>(client,'leads',businessId,'id,status,source,created_at',100),
          read<{id:string;value:number|string|null;stage:string|null;probability:number|null}>(client,'deals',businessId,'id,value,stage,probability,created_at',100),
          read<{id:string;total:number|string|null;status:string|null}>(client,'quotes',businessId,'id,total,status,created_at',100),
        ])
        const evidence: SarahEvidence[]=[]
        if(!leads.error) evidence.push({source:'leads',metric:'recent lead count',value:leads.data?.length??0,observedAt:now(),recordIds:ids(leads.data),confidence:'high'})
        if(!deals.error){const pipeline=money(deals.data??[]);evidence.push({source:'deals',metric:'recent pipeline value',value:pipeline,observedAt:now(),recordIds:ids(deals.data),confidence:'high',uncertainty:'Limited to the most recent 100 deals.'})}
        if(!quotes.error)evidence.push({source:'quotes',metric:'recent quote value',value:money(quotes.data??[]),observedAt:now(),recordIds:ids(quotes.data),confidence:'high',uncertainty:'Limited to the most recent 100 quotes.'})
        const limitations=[leads,deals,quotes].filter(r=>r.error).map(r=>r.error!.message)
        return {specialist,objective,findings:[`Sales read completed across leads, deals and quotes.`],evidence,limitations,verified:evidence.length>0&&limitations.length===0}
      }
      case 'crm': {
        const [contacts,deals]=await Promise.all([read<{id:string;deal_id:string|null;created_at:string}>(client,'contacts',businessId,'id,deal_id,created_at',100),read<{id:string;contact_id:string|null;next_action_date:string|null}>(client,'deals',businessId,'id,contact_id,next_action_date,created_at',100)])
        const evidence:SarahEvidence[]=[]
        if(!contacts.error)evidence.push({source:'contacts',metric:'recent contact count',value:contacts.data?.length??0,observedAt:now(),recordIds:ids(contacts.data),confidence:'high'})
        if(!deals.error)evidence.push({source:'deals',metric:'deals with next action dates in returned records',value:(deals.data??[]).filter(r=>Boolean(r.next_action_date)).length,observedAt:now(),recordIds:ids(deals.data),confidence:'high'})
        const limitations=[contacts,deals].filter(r=>r.error).map(r=>r.error!.message)
        return {specialist,objective,findings:[`CRM read completed for contacts and relationship signals.`],evidence,limitations,verified:evidence.length>0&&limitations.length===0}
      }
      case 'hr': {
        const [staff,leave]=await Promise.all([
          read<{id:string;active:boolean|null;department:string|null}>(client,'staff',businessId,'id,active,department,created_at',100),
          asQueryResult<{id:string;staff_id:string;status:string|null;start_date:string|null;end_date:string|null}>(client.from('leave_requests').select('id,staff_id,status,start_date,end_date,created_at').eq('business_id',businessId).order('created_at',{ascending:false}).limit(100)),
        ])
        const evidence:SarahEvidence[]=[]
        if(!staff.error)evidence.push({source:'staff',metric:'active staff in returned records',value:(staff.data??[]).filter(r=>r.active!==false).length,observedAt:now(),recordIds:ids(staff.data),confidence:'high'})
        if(!leave.error)evidence.push({source:'leave_requests',metric:'recent leave request count',value:leave.data?.length??0,observedAt:now(),recordIds:ids(leave.data),confidence:'high'})
        const limitations=[staff,leave].filter(r=>r.error).map(r=>r.error!.message)
        return {specialist,objective,findings:[`HR read completed for workforce and leave signals.`],evidence,limitations,verified:evidence.length>0&&limitations.length===0}
      }
      case 'operations': {
        const [tasks,projects]=await Promise.all([read<{id:string;status:string|null;priority:string|null;due_date:string|null}>(client,'tasks',businessId,'id,status,priority,due_date,created_at',100),read<{id:string;status:string|null;due_date:string|null}>(client,'projects',businessId,'id,status,due_date,created_at',100)])
        const evidence:SarahEvidence[]=[]
        if(!tasks.error)evidence.push({source:'tasks',metric:'recent task count',value:tasks.data?.length??0,observedAt:now(),recordIds:ids(tasks.data),confidence:'high'})
        if(!projects.error)evidence.push({source:'projects',metric:'recent project count',value:projects.data?.length??0,observedAt:now(),recordIds:ids(projects.data),confidence:'high'})
        const limitations=[tasks,projects].filter(r=>r.error).map(r=>r.error!.message)
        return {specialist,objective,findings:[`Operations read completed for tasks and projects.`],evidence,limitations,verified:evidence.length>0&&limitations.length===0}
      }
      case 'marketing': {
        const leads=await read<{id:string;source:string|null;referrer:string|null;status:string|null}>(client,'leads',businessId,'id,source,referrer,status,created_at',100)
        if(leads.error)return unavailable(specialist,objective,'leads',leads.error.message)
        const sources=new Map<string,number>(); for(const row of leads.data??[]) sources.set(row.source||'unknown',(sources.get(row.source||'unknown')??0)+1)
        return {specialist,objective,findings:[`Marketing read completed from first-party lead acquisition fields.`],evidence:[{source:'leads',metric:'lead acquisition sources in returned records',value:Object.fromEntries(sources),observedAt:now(),recordIds:ids(leads.data),confidence:'high',uncertainty:'This is first-party lead data only and is limited to the most recent 100 leads.'}],limitations:[],verified:true}
      }
      case 'meetings': {
        const [meetings,transcripts]=await Promise.all([read<{id:string;title:string|null;status:string|null;date:string|null}>(client,'meetings',businessId,'id,title,status,date,created_at',100),          asQueryResult<{id:string;meeting_id:string;processing_status:string|null;confidence_score:number|null}>(client.from('meeting_transcripts').select('id,meeting_id,processing_status,confidence_score,created_at').limit(100))])
        const evidence:SarahEvidence[]=[]
        if(!meetings.error)evidence.push({source:'meetings',metric:'recent meeting count',value:meetings.data?.length??0,observedAt:now(),recordIds:ids(meetings.data),confidence:'high'})
        if(!transcripts.error)evidence.push({source:'meeting_transcripts',metric:'recent transcript count',value:transcripts.data?.length??0,observedAt:now(),recordIds:ids(transcripts.data),confidence:'medium',uncertainty:'Transcript rows are constrained by meeting linkage/RLS; no cross-business rows are intentionally requested.'})
        const limitations=[meetings,transcripts].filter(r=>r.error).map(r=>r.error!.message)
        return {specialist,objective,findings:[`Meetings read completed for meetings and transcript processing signals.`],evidence,limitations,verified:evidence.length>0&&limitations.length===0}
      }
      case 'customer-service': {
        const tickets=await read<{id:string;status:string|null;priority:string|null;category:string|null}>(client,'tickets',businessId,'id,status,priority,category,created_at',100)
        if(tickets.error)return unavailable(specialist,objective,'tickets',tickets.error.message)
        const open=(tickets.data??[]).filter(r=>!['resolved','closed'].includes(String(r.status??'').toLowerCase())).length
        return {specialist,objective,findings:[`Customer-service read completed; ${open} returned tickets are not resolved or closed.`],evidence:[{source:'tickets',metric:'open ticket count in returned records',value:open,observedAt:now(),recordIds:ids(tickets.data),confidence:'high',uncertainty:'Limited to the most recent 100 tickets.'}],limitations:[],verified:true}
      }
      case 'platform':
        return {specialist,objective,findings:[],evidence:[],limitations:['Platform specialist is read-only in this runtime and requires platform health/observability sources; no untrusted external source is queried.'],verified:false}
      case 'business-intelligence': {
        const [leads,deals,invoices,tasks]=await Promise.all([read<{id:string}>(client,'leads',businessId,'id,created_at',100),read<{id:string;value:number|string|null}>(client,'deals',businessId,'id,value,created_at',100),read<{id:string;total:number|string|null}>(client,'invoices',businessId,'id,total,created_at',100),read<{id:string}>(client,'tasks',businessId,'id,created_at',100)])
        const evidence:SarahEvidence[]=[]
        if(!leads.error)evidence.push({source:'leads',metric:'recent leads',value:leads.data?.length??0,observedAt:now(),recordIds:ids(leads.data),confidence:'high'})
        if(!deals.error)evidence.push({source:'deals',metric:'recent pipeline value',value:money(deals.data??[]),observedAt:now(),recordIds:ids(deals.data),confidence:'high'})
        if(!invoices.error)evidence.push({source:'invoices',metric:'recent invoice value',value:money(invoices.data??[]),observedAt:now(),recordIds:ids(invoices.data),confidence:'high'})
        if(!tasks.error)evidence.push({source:'tasks',metric:'recent tasks',value:tasks.data?.length??0,observedAt:now(),recordIds:ids(tasks.data),confidence:'high'})
        const limitations=[leads,deals,invoices,tasks].filter(r=>r.error).map(r=>r.error!.message)
        return {specialist,objective,findings:[`Business-intelligence read completed across available first-party domains.`],evidence,limitations,verified:evidence.length>=2&&limitations.length===0}
      }
    }
  } catch (error) {
    return unavailable(specialist, objective, specialist, error instanceof Error ? error.message : 'Unknown read error')
  }
}
