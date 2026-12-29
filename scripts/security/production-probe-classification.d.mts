export const REQUIRED_PRODUCTION_HEADERS: string[]

export type ProductionProbeState = 'pass' | 'fail' | 'blocked'

export interface ProductionProbeResult {
  state: ProductionProbeState
  url: string
  status?: number
  missing?: string[]
  reason?: string
  cfRay?: string
  cfMitigated?: string
  server?: string
}

export function classifyProductionResponse(input: {
  url: string
  status: number
  headers: Headers
  requiredHeaders?: string[]
}): ProductionProbeResult
