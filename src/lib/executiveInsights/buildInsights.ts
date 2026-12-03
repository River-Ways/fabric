import { formatCurrency } from '../format';
import type {
  InsightsData, Kpi, RawInsights, Range, StaffLoad, Suggestion,
} from './types';

export const OVER_CAPACITY = 5;
export const BUSY = 3;

export function formatKpi(kpi: Kpi, value = kpi.value): string {
  return kpi.format === 'currency'
    ? formatCurrency(value, kpi.currency)
    : Math.round(value).toLocaleString();
}

export function buildInsights(raw: RawInsights, range: Range): InsightsData {
  const highWorkload = raw.load.filter((person) => person.open >= OVER_CAPACITY).length;
  const busiest = [...raw.load].sort((a, b) => b.open - a.open)[0];
  const change = raw.collectedPrev > 0
    ? Math.round(((raw.collected - raw.collectedPrev) / raw.collectedPrev) * 100)
    : null;
  const otherCurrencyTotals = Object.entries(raw.collectedByCurrency)
    .filter(([currency, amount]) => currency !== raw.baseCurrency && amount > 0)
    .sort(([a], [b]) => a.localeCompare(b))
    .map(([currency, amount]) => `${currency} ${new Intl.NumberFormat(undefined, { maximumFractionDigits: 2 }).format(amount)}`);
  const collectionNote = [
    change === null
      ? `No ${raw.baseCurrency} invoice-linked payments in the preceding period`
      : `${change >= 0 ? 'Up' : 'Down'} ${Math.abs(change)}% vs. preceding period in ${raw.baseCurrency}`,
    otherCurrencyTotals.length
      ? `Other currencies kept separate (not converted): ${otherCurrencyTotals.join(', ')}`
      : null,
  ].filter(Boolean).join(' · ');

  const kpis: Kpi[] = [
    {
      id: 'open-deals',
      label: 'Open deals',
      value: raw.openDeals,
      format: 'number',
      to: '/app/crm',
      tone: 'ok',
      note: `${raw.wonInRange} deals entered Won in the last ${range} days`,
    },
    {
      id: 'collected',
      label: `Payments received · ${range} days (${raw.baseCurrency})`,
      value: raw.collected,
      format: 'currency',
      currency: raw.baseCurrency,
      to: '/app/finance',
      tone: change !== null && change < 0 ? 'warn' : 'ok',
      note: collectionNote,
    },
    {
      id: 'overdue',
      label: 'Overdue invoices',
      value: raw.overdueInvoices,
      format: 'number',
      to: '/app/finance',
      tone: raw.overdueInvoices === 0 ? 'ok' : raw.overdueInvoices <= 3 ? 'warn' : 'bad',
      note: raw.overdueInvoices === 0
        ? 'No invoices are currently overdue'
        : `${formatCurrency(raw.overdueAmount)} outstanding`,
    },
    {
      id: 'workload',
      label: 'People with high deal workload',
      value: highWorkload,
      format: 'number',
      to: '/app/organization',
      tone: highWorkload === 0 ? 'ok' : highWorkload === 1 ? 'warn' : 'bad',
      note: !busiest || busiest.open === 0
        ? 'No open-deal workload recorded'
        : `${busiest.name} has the most open deals (${busiest.open})`,
    },
  ];

  const invoiceLabels = { paid: 'Paid', due: 'Due', overdue: 'Overdue' } as const;
  const invoiceTones = { paid: 'ok', due: 'neutral', overdue: 'bad' } as const;

  return {
    kpis,
    volume: raw.volume,
    load: raw.load,
    hasActivity:
      raw.openDeals > 0 ||
      raw.wonInRange > 0 ||
      raw.collected > 0 ||
      raw.overdueInvoices > 0 ||
      raw.invoiceStatus.some((item) => item.count > 0) ||
      raw.volume.some((point) => point.created + point.closed > 0),
    bars: [
      {
        id: 'pipeline',
        title: 'Sales pipeline',
        to: '/app/crm',
        segments: raw.pipeline.map((item) => ({
          key: item.stage,
          label: item.stage,
          count: item.count,
          tone: 'neutral' as const,
        })),
      },
      {
        id: 'invoices',
        title: 'Invoices · current status',
        to: '/app/finance',
        segments: raw.invoiceStatus.map((item) => ({
          key: item.status,
          label: invoiceLabels[item.status],
          count: item.count,
          tone: invoiceTones[item.status],
        })),
      },
    ],
  };
}

/** Draft-only heuristic. It never changes deal ownership or staff assignments. */
export function suggestRebalance(load: StaffLoad[]): Suggestion[] {
  const teams = new Map<string, StaffLoad[]>();
  for (const person of load) {
    if (!person.team || person.team === 'Unassigned') continue;
    teams.set(person.team, [...(teams.get(person.team) ?? []), person]);
  }

  return [...teams.entries()]
    .flatMap(([team, people]) => {
      const sorted = [...people].sort((a, b) => b.open - a.open);
      const from = sorted[0];
      const to = sorted[sorted.length - 1];
      if (sorted.length < 2 || from.open < OVER_CAPACITY || from.open - to.open < 3) return [];
      const count = Math.floor((from.open - to.open) / 2);
      return [{
        id: `${team}:${from.id}>${to.id}`,
        title: `Review ${count} open deal(s) for reassignment`,
        evidence: `Within ${team}, ${from.name} has ${from.open} open deals and ${to.name} has ${to.open}.`,
        from,
        to,
        count,
        team,
      }];
    })
    .sort((a, b) => (b.from.open - b.to.open) - (a.from.open - a.to.open))
    .slice(0, 2);
}

