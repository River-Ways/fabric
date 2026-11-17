import { supabase } from './supabase'

export type SarahAdjudicationResult = {
  status: 'verified' | 'partially_verified' | 'blocked'
  answer: string
  claims: string[]
  evidence: Array<{ source:string; metric:string; value:unknown; observedAt:string; recordIds?:string[]; confidence:'high'|'medium'|'low'; uncertainty?:string }>
  limitations: string[]
  verification: string
  specialist?: string
}

export async function adjudicateSarahQuestion(question:string,businessId?:string):Promise<SarahAdjudicationResult>{
  const q=question.trim()
  if(!q) throw new Error('Question is required.')
  const {data,error}=await supabase.functions.invoke('sarah-adjudicate',{body:{question:q,business_id:businessId}})
  if(error) throw error
  if(data?.error) throw new Error(data.error)
  return {...data.adjudication,specialist:data.specialist}
}
