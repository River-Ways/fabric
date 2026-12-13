export interface FactoryContractCheck {
  id: string
  status: 'PASS' | 'FAIL'
  detail: string
}

export interface FactoryContractReport {
  schema: 'avenize.software-factory-contract.v1'
  verdict: 'PASS' | 'FAIL'
  checks: FactoryContractCheck[]
  failures: FactoryContractCheck[]
  summary: { total: number; passed: number; failed: number }
}

export function evaluateFactoryContract(root?: string): FactoryContractReport
