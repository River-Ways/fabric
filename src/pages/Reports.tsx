import { formatCurrency } from '../lib/format'
import { useCallback, useEffect, useRef, useState } from 'react'
import { supabase } from '../lib/supabase'
import { useBusiness } from '../lib/BusinessContext'
import FeatureSuggestions from '../components/FeatureSuggestions'
import AvenizeState from '../components/AvenizeState'

const iso=(d:Date)=>d.toISOString().slice(0,10)
const money=(n:number)=>formatCurrency(n, undefined)
const EMPTY_STATS={dealsWon:0,revenueClosed:0,invoicesPaid:0,paymentsReceived:0,invoicesOutstanding:0,totalTasks:0,completedTasks:0}

export default function Reports(){
 const {activeBusinessId,businessLoading}=useBusiness();const businessId=activeBusinessId;const [from,setFrom]=useState(()=>iso(new Date(new Date().getFullYear(),new Date().getMonth(),1)));const [to,setTo]=useState(()=>iso(new Date()));const [loading,setLoading]=useState(true);const [error,setError]=useState<string|null>(null);const [stats,setStats]=useState({dealsWon:0,revenueClosed:0,invoicesPaid:0,paymentsReceived:0,invoicesOutstanding:0,totalTasks:0,completedTasks:0})
 const requestId=useRef(0)
 const load=useCallback(async()=>{
  const request=++requestId.current
  if(businessLoading){
   setStats(EMPTY_STATS);setError(null);setLoading(true);return
  }
  if(!businessId){
   setStats(EMPTY_STATS);setLoading(false);setError('Choose a verified business workspace to view reports.');return
  }
  if(from>to){
   setLoading(false);setError('The start date must be on or before the end date.');setStats(EMPTY_STATS);return
  }
  setLoading(true);setError(null);setStats(EMPTY_STATS)
  const start=`${from}T00:00:00`
  const end=`${to}T23:59:59.999`
  try{
   const [d,paid,received,unpaid,t,done]=await Promise.all([
    supabase.from('business_events').select('entity_id,payload').eq('business_id',businessId).eq('event_type','DealWon').gte('occurred_at',start).lte('occurred_at',end),
    supabase.from('invoices').select('total').eq('business_id',businessId).eq('status','paid').gte('updated_at',start).lte('updated_at',end),
    supabase.from('payments').select('amount').eq('business_id',businessId).not('invoice_id','is',null).gte('date',from).lte('date',to),
    supabase.from('invoices').select('total').eq('business_id',businessId).in('status',['sent','overdue']).lte('updated_at',end),
    supabase.from('tasks').select('id').eq('business_id',businessId).gte('created_at',start).lte('created_at',end),
    supabase.from('tasks').select('id').eq('business_id',businessId).eq('status','done').gte('completed_at',start).lte('completed_at',end),
   ])
   if(request!==requestId.current)return
   const first=d.error||paid.error||received.error||unpaid.error||t.error||done.error
   if(first){
    setError('Report data could not be loaded. Metrics are unavailable rather than zero.')
    setStats(EMPTY_STATS)
   }else{
    setStats({
     dealsWon:d.data?.length??0,
     revenueClosed:(d.data??[]).reduce((s,x)=>s+Number((x.payload as Record<string,unknown>)?.value||0),0),
     invoicesPaid:(paid.data??[]).reduce((s,x)=>s+Number(x.total||0),0),
     paymentsReceived:(received.data??[]).reduce((s,x)=>s+Number(x.amount||0),0),
     invoicesOutstanding:(unpaid.data??[]).reduce((s,x)=>s+Number(x.total||0),0),
     totalTasks:t.data?.length??0,
     completedTasks:done.data?.length??0,
    })
   }
  }catch(loadError){
   if(request!==requestId.current)return
   console.error('Report data lookup failed:',loadError)
   setError('Report data could not be loaded. Metrics are unavailable rather than zero.')
   setStats(EMPTY_STATS)
  }finally{
   if(request===requestId.current)setLoading(false)
  }
 },[businessId,businessLoading,from,to])
 useEffect(()=>{void load();return()=>{requestId.current++}},[load])
 if(loading)return <div><h1 className="text-xl font-medium mb-6">Reports</h1><AvenizeState kind="loading" title="Preparing your reports" description="Loading the selected business period." /></div>
 return <div><div className="flex flex-wrap justify-between gap-3 mb-5"><div><h1 className="text-xl font-medium">Reports</h1><p className="text-sm opacity-70 mt-1">Deterministic metrics for the selected period</p></div><div className="flex gap-2"><input type="date" className="border rounded-lg p-2" value={from} onChange={e=>setFrom(e.target.value)}/><input type="date" className="border rounded-lg p-2" value={to} onChange={e=>setTo(e.target.value)}/></div></div>{error?<AvenizeState kind="error" title="Reports are unavailable" description={error}><button type="button" onClick={()=>void load()} className="avenize-state__action">Try again</button></AvenizeState>:stats.totalTasks===0&&stats.completedTasks===0&&stats.dealsWon===0&&stats.invoicesPaid===0&&stats.paymentsReceived===0&&stats.invoicesOutstanding===0?<AvenizeState kind="empty" title="No activity in this period" description="Choose a wider date range or return when your business has activity to report." />:<><div className="rounded-2xl border divide-y">{[{label:'Deals won (entered Won in period)',value:String(stats.dealsWon)},{label:'Revenue value of those deals',value:money(stats.revenueClosed)},{label:'Invoices marked paid in period',value:money(stats.invoicesPaid)},{label:'Payments received in period (from payment records)',value:money(stats.paymentsReceived)},{label:'Outstanding invoices updated by period end (current status)',value:money(stats.invoicesOutstanding)},{label:'Tasks created in period',value:String(stats.totalTasks)},{label:'Tasks completed in period',value:String(stats.completedTasks)}].map(r=><div key={r.label} className="px-4 py-3 flex justify-between gap-4 text-sm"><span className="opacity-60">{r.label}</span><span className="font-medium">{r.value}</span></div>)}</div><p className="text-xs opacity-50 mt-4">Invoice paid timing uses invoice updated_at as a proxy because this query does not use a dedicated paid_at timestamp. Payments received sums invoice-linked payment records (invoice_id not null) for this business by payment date, so it cannot count unrelated payments or another business's records; refunds are not netted out. Outstanding invoices are filtered by current status and update time, not a historical status snapshot. Task creation and completion are separate period counts. Deals won counts DealWon events from the business event ledger by occurrence time, so a deal counts in the period it entered Won regardless of later edits.</p></>}<FeatureSuggestions suggestions={[{label:'Finance',path:'/app/finance',description:'Financial reports'},{label:'Projects',path:'/app/projects',description:'Project analytics'},{label:'CRM',path:'/app/crm',description:'Sales reports'}]}/></div>
}
