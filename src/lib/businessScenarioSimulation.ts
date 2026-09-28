export type ScenarioActor = 'customer' | 'sales' | 'finance' | 'operations' | 'people'

export type ScenarioKind =
  | 'price_change'
  | 'marketing_spend'
  | 'sales_capacity'
  | 'customer_loss'
  | 'headcount_change'

export type ScenarioBaseline = {
  revenueMinor: number
  grossProfitMinor: number
  marketingSpendMinor: number
  customers: number
  conversionRate: number
  averageOrderValueMinor: number
  salesCapacity: number
  monthlyPayrollMinor: number
}

export type ScenarioChange = {
  priceChangePct?: number
  marketingSpendChangePct?: number
  salesCapacityChangePct?: number
  customerLossPct?: number
  headcountChange?: number
  averageSalaryMinor?: number
  durationMonths?: number
}

export type ScenarioActorImpact = {
  actor: ScenarioActor
  direction: 'up' | 'down' | 'mixed' | 'neutral'
  magnitudePct: number
  explanation: string
}

export type ScenarioRehearsal = {
  engine: 'avenize-deterministic-rehearsal-v1'
  kind: ScenarioKind
  baseline: ScenarioBaseline
  change: ScenarioChange
  projected: {
    customers: number
    revenueMinor: number
    grossProfitMinor: number
    marketingSpendMinor: number
    monthlyPayrollMinor: number
    profitAfterOperatingChangesMinor: number
  }
  deltas: {
    revenueMinor: number
    grossProfitMinor: number
    monthlyCashImpactMinor: number
  }
  actors: ScenarioActorImpact[]
  causalChain: string[]
  assumptions: string[]
  evidenceNeeded: string[]
  limitations: string[]
}

const clampPct = (value: number) => Math.max(-100, Math.min(500, value))
const positive = (value: number) => Math.max(0, value)

export function rehearseScenario(
  kind: ScenarioKind,
  baseline: ScenarioBaseline,
  change: ScenarioChange,
): ScenarioRehearsal {
  const pricePct = clampPct(change.priceChangePct ?? 0)
  const spendPct = clampPct(change.marketingSpendChangePct ?? 0)
  const capacityPct = clampPct(change.salesCapacityChangePct ?? 0)
  const lossPct = Math.max(0, Math.min(100, change.customerLossPct ?? 0))
  const headcount = change.headcountChange ?? 0
  const salary = positive(change.averageSalaryMinor ?? 0)
  const durationMonths = Math.max(1, change.durationMonths ?? 1)

  const priceMultiplier = 1 + pricePct / 100
  const spendMultiplier = 1 + spendPct / 100
  const capacityMultiplier = Math.max(0, 1 + capacityPct / 100)
  const customerMultiplier = Math.max(0, 1 - lossPct / 100)
  const headcountPayrollDelta = (headcount * salary) / 12

  let projectedCustomers = baseline.customers
  let projectedRevenue = baseline.revenueMinor
  const projectedMarketingSpend = baseline.marketingSpendMinor * spendMultiplier
  const projectedPayroll = baseline.monthlyPayrollMinor + headcountPayrollDelta

  if (kind === 'price_change') {
    projectedRevenue *= priceMultiplier
    projectedCustomers *= Math.max(0, 1 - (pricePct / 100) * 0.35)
  }
  if (kind === 'marketing_spend') {
    projectedCustomers *= Math.max(0, 1 + (spendPct / 100) * 0.55)
  }
  if (kind === 'sales_capacity') {
    projectedCustomers *= capacityMultiplier
  }
  if (kind === 'customer_loss') {
    projectedCustomers *= customerMultiplier
  }
  if (kind === 'headcount_change') {
    projectedCustomers *= Math.max(0, 1 + (headcount / Math.max(1, baseline.salesCapacity)) * 0.25)
  }

  const customerDrivenRevenue = projectedCustomers * baseline.averageOrderValueMinor
  projectedRevenue = kind === 'price_change'
    ? customerDrivenRevenue * priceMultiplier
    : customerDrivenRevenue

  const baselineMargin = baseline.revenueMinor > 0
    ? baseline.grossProfitMinor / baseline.revenueMinor
    : 0
  const projectedGrossProfit = projectedRevenue * baselineMargin
  const profitAfterChanges =
    projectedGrossProfit - projectedMarketingSpend - projectedPayroll * durationMonths
  const baselineProfitAfterChanges =
    baseline.grossProfitMinor - baseline.marketingSpendMinor - baseline.monthlyPayrollMinor * durationMonths

  const actors: ScenarioActorImpact[] = []

  if (kind === 'price_change') {
    actors.push(
      { actor: 'customer', direction: pricePct > 0 ? 'down' : 'up', magnitudePct: Math.abs(pricePct) * 0.35, explanation: 'Demand is rehearsed as changing with price; observed elasticity can replace this assumption.' },
      { actor: 'sales', direction: pricePct > 0 ? 'down' : 'up', magnitudePct: Math.abs(pricePct) * 0.2, explanation: 'Sales volume follows the rehearsed customer-demand response.' },
      { actor: 'finance', direction: pricePct > 0 ? 'up' : 'down', magnitudePct: Math.abs(pricePct), explanation: 'Unit economics change directly with price while volume changes are modeled separately.' },
    )
  }

  if (kind === 'marketing_spend') {
    actors.push(
      { actor: 'sales', direction: spendPct >= 0 ? 'up' : 'down', magnitudePct: Math.abs(spendPct) * 0.55, explanation: 'Acquisition volume is rehearsed from the change in marketing investment.' },
      { actor: 'finance', direction: spendPct >= 0 ? 'down' : 'up', magnitudePct: Math.abs(spendPct), explanation: 'Marketing spend changes immediately affect operating cash use.' },
      { actor: 'customer', direction: spendPct >= 0 ? 'up' : 'down', magnitudePct: Math.abs(spendPct) * 0.55, explanation: 'Acquisition activity changes the modeled customer flow.' },
    )
  }

  if (kind === 'sales_capacity') {
    actors.push(
      { actor: 'sales', direction: capacityPct >= 0 ? 'up' : 'down', magnitudePct: Math.abs(capacityPct), explanation: 'Sales capacity is the direct scenario variable.' },
      { actor: 'customer', direction: capacityPct >= 0 ? 'up' : 'down', magnitudePct: Math.abs(capacityPct), explanation: 'Customer throughput follows the rehearsed sales-capacity change.' },
      { actor: 'operations', direction: capacityPct >= 0 ? 'up' : 'down', magnitudePct: Math.abs(capacityPct) * 0.5, explanation: 'Higher throughput can increase operational load.' },
    )
  }

  if (kind === 'customer_loss') {
    actors.push(
      { actor: 'customer', direction: 'down', magnitudePct: lossPct, explanation: 'The scenario removes the specified share of the customer base.' },
      { actor: 'sales', direction: 'down', magnitudePct: lossPct, explanation: 'Lost customers reduce the modeled revenue base.' },
      { actor: 'finance', direction: 'down', magnitudePct: lossPct, explanation: 'Revenue and gross-profit exposure follows the reduced customer base.' },
      { actor: 'operations', direction: 'down', magnitudePct: lossPct * 0.5, explanation: 'Lower demand may reduce operating load, but fixed costs remain.' },
    )
  }

  if (kind === 'headcount_change') {
    actors.push(
      { actor: 'people', direction: headcount >= 0 ? 'up' : 'down', magnitudePct: Math.abs(headcount), explanation: 'The scenario changes workforce size directly.' },
      { actor: 'finance', direction: headcount >= 0 ? 'down' : 'up', magnitudePct: Math.abs(headcount), explanation: 'Payroll changes with the modeled headcount and average salary.' },
      { actor: 'sales', direction: headcount >= 0 ? 'up' : 'down', magnitudePct: Math.abs(headcount) * 0.25, explanation: 'A small throughput effect is rehearsed from additional capacity.' },
    )
  }

  return {
    engine: 'avenize-deterministic-rehearsal-v1',
    kind,
    baseline,
    change,
    projected: {
      customers: positive(projectedCustomers),
      revenueMinor: positive(projectedRevenue),
      grossProfitMinor: positive(projectedGrossProfit),
      marketingSpendMinor: positive(projectedMarketingSpend),
      monthlyPayrollMinor: positive(projectedPayroll),
      profitAfterOperatingChangesMinor: profitAfterChanges,
    },
    deltas: {
      revenueMinor: projectedRevenue - baseline.revenueMinor,
      grossProfitMinor: projectedGrossProfit - baseline.grossProfitMinor,
      monthlyCashImpactMinor: profitAfterChanges - baselineProfitAfterChanges,
    },
    actors,
    causalChain: [
      'Scenario change is applied to the relevant business driver.',
      'The driver changes one or more operating actors.',
      'Actor effects flow into customers, revenue, gross profit, cash use and operating load.',
      'The resulting estimate is compared with the verified baseline.',
    ],
    assumptions: [
      'This is a deterministic rehearsal, not a prediction guarantee.',
      'Average order value and baseline gross-margin percentage remain stable unless the scenario changes price.',
      'Observed company-specific elasticity should replace generic response factors when sufficient history exists.',
      'Fixed costs and external market shocks are not automatically inferred.',
    ],
    evidenceNeeded: [
      'Recent revenue and gross-profit history.',
      'Observed customer volume and conversion history.',
      'Actual marketing spend and acquisition cost where applicable.',
      'Known capacity constraints and current staffing.',
    ],
    limitations: [
      'No autonomous agent behavior is used in v1.',
      'No external market data is introduced.',
      'The model does not establish causality from historical correlation.',
      'Human review is required before any operational action.',
    ],
  }
}
