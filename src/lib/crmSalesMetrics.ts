export type CrmSalesDeal = {
  id: string
  title: string
  contact_name: string
  stage: 'hot' | 'active' | 'proposal' | 'negotiation' | 'won' | 'lost'
  value: number | null
  probability: number | null
  created_at: string
}

export const CRM_SALES_STAGES = [
  { key: 'hot', label: 'Hot' },
  { key: 'active', label: 'Active' },
  { key: 'proposal', label: 'Proposal' },
  { key: 'negotiation', label: 'Negotiation' },
  { key: 'won', label: 'Won' },
  { key: 'lost', label: 'Lost' },
] as const

const amount = (value: number | null | undefined) =>
  Number.isFinite(Number(value)) ? Number(value) : 0

export function getCrmSalesMetrics(deals: CrmSalesDeal[]) {
  const openDeals = deals.filter(deal => deal.stage !== 'won' && deal.stage !== 'lost')
  const wonDeals = deals.filter(deal => deal.stage === 'won')
  const lostDeals = deals.filter(deal => deal.stage === 'lost')
  const closedCount = wonDeals.length + lostDeals.length

  return {
    totalDeals: deals.length,
    openCount: openDeals.length,
    openPipeline: openDeals.reduce((total, deal) => total + amount(deal.value), 0),
    weightedPipeline: openDeals.reduce((total, deal) => {
      const probability = Math.min(100, Math.max(0, amount(deal.probability)))
      return total + amount(deal.value) * probability / 100
    }, 0),
    wonRevenue: wonDeals.reduce((total, deal) => total + amount(deal.value), 0),
    wonCount: wonDeals.length,
    lostCount: lostDeals.length,
    closedCount,
    winRate: closedCount > 0 ? wonDeals.length / closedCount * 100 : null,
    stages: CRM_SALES_STAGES.map(stage => {
      const stageDeals = deals.filter(deal => deal.stage === stage.key)
      return {
        ...stage,
        count: stageDeals.length,
        value: stageDeals.reduce((total, deal) => total + amount(deal.value), 0),
      }
    }),
  }
}

export function getRecentCrmDeals<T extends Pick<CrmSalesDeal, 'created_at'>>(deals: T[], limit = 5) {
  return [...deals]
    .filter(deal => Number.isFinite(Date.parse(deal.created_at)))
    .sort((a, b) => Date.parse(b.created_at) - Date.parse(a.created_at))
    .slice(0, Math.max(0, limit))
}
