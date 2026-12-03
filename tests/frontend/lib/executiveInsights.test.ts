import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { describe, expect, it } from 'vitest';
import { buildInsights, suggestRebalance } from '../../../src/lib/executiveInsights/buildInsights';
import { dayKey, invoiceStatusBucket, outstandingInvoiceBalance, summarizePaymentCollections } from '../../../src/lib/executiveInsights/supabaseFetcher';
import type { RawInsights, StaffLoad } from '../../../src/lib/executiveInsights/types';

// Vitest may expose a non-file import.meta.url in transformed test modules.
// Resolve from the repository working directory so this contract test is portable in CI.
const fetcherSource = readFileSync(resolve(process.cwd(), 'src/lib/executiveInsights/supabaseFetcher.ts'), 'utf8');

const empty: RawInsights = {
  openDeals: 0,
  wonInRange: 0,
  overdueInvoices: 0,
  overdueAmount: 0,
  baseCurrency: 'NGN',
  collected: 0,
  collectedPrev: 0,
  collectedByCurrency: {},
  collectedPrevByCurrency: {},
  volume: [],
  load: [],
  pipeline: [],
  invoiceStatus: [
    { status: 'paid', count: 0 },
    { status: 'due', count: 0 },
    { status: 'overdue', count: 0 },
  ],
};

describe('Executive Insights calculations', () => {
  it('labels the workload metric as a deal-workload proxy, not measured capacity', () => {
    const raw = {
      ...empty,
      load: [{ id: 'a', name: 'A', role: 'Sales', team: 'Sales', open: 5 }],
    };
    const result = buildInsights(raw, 14);
    expect(result.kpis[3].label).toBe('People with high deal workload');
    expect(result.kpis[3].value).toBe(1);
    expect(result.kpis[3].note).toContain('A has the most open deals');
  });

  it('includes financial activity in the activity decision', () => {
    const result = buildInsights({ ...empty, collected: 1200 }, 7);
    expect(result.hasActivity).toBe(true);
  });

  it('compares collections in the business base currency and keeps foreign currencies separate', () => {
    const result = buildInsights({
      ...empty,
      collected: 75,
      collectedPrev: 100,
      collectedByCurrency: { NGN: 75, USD: 1200, EUR: 50 },
    }, 30);
    expect(result.kpis[1].label).toContain('(NGN)');
    expect(result.kpis[1].currency).toBe('NGN');
    expect(result.kpis[1].note).toContain('Down 25%');
    expect(result.kpis[1].note).toContain('Other currencies kept separate (not converted)');
    expect(result.kpis[1].note).toContain('USD');
    expect(result.kpis[1].note).toContain('EUR');
    const noBaseline = buildInsights({ ...empty, collected: 75, collectedPrev: 0 }, 30);
    expect(noBaseline.kpis[1].note).toContain('No NGN invoice-linked payments');
  });

  it('aggregates payments only within matching currencies and nets recorded refunds', () => {
    const totals = summarizePaymentCollections([
      { amount: 500, refunded_amount: 50, currency: 'NGN', date: '2026-12-03' },
      { amount: 100, refunded_amount: 0, currency: 'USD', date: '2026-12-03' },
      { amount: 300, refunded_amount: 0, currency: 'NGN', date: '2026-11-20' },
      { amount: 50, refunded_amount: 0, currency: 'EUR', date: '2026-11-20' },
    ], 'NGN', '2026-11-27', '2026-11-20', '2026-12-03');

    expect(totals.collected).toBe(450);
    expect(totals.collectedPrev).toBe(300);
    expect(totals.collectedByCurrency).toEqual({ NGN: 450, USD: 100 });
    expect(totals.collectedPrevByCurrency).toEqual({ NGN: 300, EUR: 50 });
  });

  it('fails closed when a payment currency code is malformed', () => {
    expect(() => summarizePaymentCollections([
      { amount: 100, currency: 'Naira', date: '2026-12-03' },
    ], 'NGN', '2026-11-27', '2026-11-20', '2026-12-03'))
      .toThrow('invalid currency code');
  });

  it('creates draft suggestions only for named departments with an imbalance', () => {
    const load: StaffLoad[] = [
      { id: 'a', name: 'A', role: 'Sales', team: 'Sales', open: 9 },
      { id: 'b', name: 'B', role: 'Sales', team: 'Sales', open: 2 },
      { id: 'c', name: 'C', role: 'Sales', team: 'Unassigned', open: 12 },
      { id: 'd', name: 'D', role: 'Sales', team: 'Unassigned', open: 0 },
    ];
    const suggestions = suggestRebalance(load);
    expect(suggestions).toHaveLength(1);
    expect(suggestions[0].count).toBe(3);
    expect(suggestions[0].team).toBe('Sales');
  });

  it('returns no suggestions when no department meets the review threshold', () => {
    expect(suggestRebalance([
      { id: 'a', name: 'A', role: 'Sales', team: 'Sales', open: 4 },
      { id: 'b', name: 'B', role: 'Sales', team: 'Sales', open: 1 },
    ])).toEqual([]);
  });
  it('preserves date-only values as calendar days across time zones', () => {
    expect(dayKey('2026-12-03')).toBe('2026-12-03');
    expect(dayKey('2026-02-31')).toBeNull();
    expect(dayKey('not-a-date')).toBeNull();
  });

  it('uses the server-derived invoice balance instead of overestimating from stale paid totals', () => {
    expect(outstandingInvoiceBalance({ balance: '12.50', total: 100, amount_paid: 80 })).toBe(12.5);
  });

  it('falls back to total less paid only when the canonical balance is unavailable', () => {
    expect(outstandingInvoiceBalance({ balance: null, total: 100, amount_paid: 80 })).toBe(20);
    expect(outstandingInvoiceBalance({ balance: undefined, total: 100, amount_paid: 120 })).toBe(0);
  });

  it('counts partially paid invoices as due or overdue based on their due date', () => {
    expect(invoiceStatusBucket({ status: 'partially_paid', due_date: '2026-12-04' }, '2026-12-03')).toBe('due');
    expect(invoiceStatusBucket({ status: 'partially_paid', due_date: '2026-12-02' }, '2026-12-03')).toBe('overdue');
    expect(invoiceStatusBucket({ status: 'sent', due_date: '2026-12-03' }, '2026-12-03')).toBe('due');
    expect(invoiceStatusBucket({ status: 'paid', due_date: '2026-12-01' }, '2026-12-03')).toBe('paid');
    expect(invoiceStatusBucket({ status: 'cancelled', due_date: '2026-12-01' }, '2026-12-03')).toBeNull();
  });

  it('keeps every paginated insight read tenant-filtered and deterministically ordered', () => {
    expect(fetcherSource.match(/\.eq\('business_id', businessId\)/g)).toHaveLength(5);
    expect(fetcherSource).toContain(".from('businesses').select('base_currency').eq('id', businessId)");
    expect(fetcherSource).toContain("select('base_currency')");
    expect(fetcherSource).toContain("select('id,amount,refunded_amount,date,invoice_id,status,currency')");
    expect(fetcherSource).toContain('collectedByCurrency[currency]');
    expect(fetcherSource).toContain('if (currency === baseCurrency) collected += net');
    expect(fetcherSource.match(/\.order\(/g)?.length).toBeGreaterThanOrEqual(7);
    expect(fetcherSource).toContain(".order('date', { ascending: true })");
    expect(fetcherSource).toContain(".order('occurred_at', { ascending: true })");
  });

});
