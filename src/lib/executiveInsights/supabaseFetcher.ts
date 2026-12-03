import type { SupabaseClient } from '@supabase/supabase-js';
import type { DayPoint, InsightsFetcher, Range, RawInsights, StaffLoad } from './types';

const PAGE_SIZE = 500;
const WON_STAGES = new Set(['won', 'closed_won', 'closed-won']);
const LOST_STAGES = new Set(['lost', 'closed_lost', 'closed-lost']);

type Row = Record<string, unknown>;

function finite(value: unknown): number {
  const parsed = typeof value === 'number' ? value : Number(value ?? 0);
  return Number.isFinite(parsed) ? parsed : 0;
}

export function outstandingInvoiceBalance(invoice: { balance?: unknown; total?: unknown; amount_paid?: unknown }): number {
  const canonicalBalance = invoice.balance;
  if (canonicalBalance !== null && canonicalBalance !== undefined && Number.isFinite(Number(canonicalBalance))) {
    return Math.max(0, Number(canonicalBalance));
  }
  return Math.max(0, finite(invoice.total) - finite(invoice.amount_paid));
}

export function invoiceStatusBucket(
  invoice: { status?: unknown; due_date?: unknown },
  today: string,
): 'paid' | 'due' | 'overdue' | null {
  const status = String(invoice.status ?? '').toLowerCase();
  if (status === 'paid') return 'paid';
  if (status !== 'sent' && status !== 'partially_paid' && status !== 'overdue') return null;
  const dueDate = typeof invoice.due_date === 'string' ? invoice.due_date.slice(0, 10) : '';
  return status === 'overdue' || (dueDate !== '' && dueDate < today) ? 'overdue' : 'due';
}

function localDate(date: Date): string {
  const year = date.getFullYear();
  const month = String(date.getMonth() + 1).padStart(2, '0');
  const day = String(date.getDate()).padStart(2, '0');
  return `${year}-${month}-${day}`;
}

function localBoundary(date: Date, endOfDay = false): string {
  const offset = -date.getTimezoneOffset();
  const sign = offset >= 0 ? '+' : '-';
  const absolute = Math.abs(offset);
  const hours = String(Math.floor(absolute / 60)).padStart(2, '0');
  const minutes = String(absolute % 60).padStart(2, '0');
  return `${localDate(date)}T${endOfDay ? '23:59:59.999' : '00:00:00'}${sign}${hours}:${minutes}`;
}

function addDays(date: Date, amount: number): Date {
  const next = new Date(date.getFullYear(), date.getMonth(), date.getDate());
  next.setDate(next.getDate() + amount);
  return next;
}

async function readPages<T>(
  makeQuery: (from: number, to: number) => any,
  signal: AbortSignal,
): Promise<T[]> {
  const rows: T[] = [];
  for (let offset = 0; ; offset += PAGE_SIZE) {
    if (signal.aborted) throw new DOMException('Request aborted', 'AbortError');
    const { data, error } = await makeQuery(offset, offset + PAGE_SIZE - 1).abortSignal(signal);
    if (error) throw new Error(error.message);
    const page = (data ?? []) as T[];
    rows.push(...page);
    if (page.length < PAGE_SIZE) return rows;
  }
}

function isWon(stage: unknown): boolean {
  return WON_STAGES.has(String(stage ?? '').toLowerCase());
}

function isLost(stage: unknown): boolean {
  return LOST_STAGES.has(String(stage ?? '').toLowerCase());
}

export function summarizePaymentCollections(
  payments: Array<{ amount?: unknown; refunded_amount?: unknown; currency?: unknown; date?: unknown }>,
  baseCurrency: string,
  currentStartKey: string,
  previousStartKey: string,
  todayKey: string,
) {
  let collected = 0;
  let collectedPrev = 0;
  const collectedByCurrency: Record<string, number> = {};
  const collectedPrevByCurrency: Record<string, number> = {};

  for (const payment of payments) {
    const gross = finite(payment.amount);
    const refunded = Math.max(0, finite(payment.refunded_amount));
    const net = Math.max(0, gross - refunded);
    const currency = String(payment.currency ?? '').trim().toUpperCase();
    if (!/^[A-Z]{3}$/.test(currency)) {
      throw new Error('A payment has an invalid currency code; payment totals are unavailable');
    }
    const date = String(payment.date ?? '').slice(0, 10);
    if (date >= currentStartKey && date <= todayKey) {
      collectedByCurrency[currency] = (collectedByCurrency[currency] ?? 0) + net;
      if (currency === baseCurrency) collected += net;
    } else if (date >= previousStartKey && date < currentStartKey) {
      collectedPrevByCurrency[currency] = (collectedPrevByCurrency[currency] ?? 0) + net;
      if (currency === baseCurrency) collectedPrev += net;
    }
  }

  return { collected, collectedPrev, collectedByCurrency, collectedPrevByCurrency };
}

export function dayKey(value: unknown): string | null {
  if (typeof value !== 'string' || !value) return null;
  // Database DATE values represent calendar days, not UTC instants. Preserve
  // their literal day so users west of UTC do not see them shifted backwards.
  if (/^\d{4}-\d{2}-\d{2}$/.test(value)) {
    const parsedDate = new Date(`${value}T00:00:00.000Z`);
    return !Number.isNaN(parsedDate.getTime()) && parsedDate.toISOString().slice(0, 10) === value
      ? value
      : null;
  }
  const parsed = new Date(value);
  return Number.isNaN(parsed.getTime()) ? null : localDate(parsed);
}

/**
 * Reads the canonical tenant-scoped tables directly. RLS remains authoritative;
 * every request also carries the active business_id as a defence-in-depth filter.
 */
export function makeSupabaseFetcher(
  db: SupabaseClient,
  businessId: string,
): InsightsFetcher {
  return async (range: Range, signal: AbortSignal): Promise<RawInsights> => {
    if (![7, 14, 30].includes(range)) throw new Error('Unsupported insights range');
    if (!businessId) throw new Error('An active business is required');

    const today = new Date();
    const currentStart = addDays(today, -(range - 1));
    const previousStart = addDays(currentStart, -range);
    const currentStartKey = localDate(currentStart);
    const previousStartKey = localDate(previousStart);
    const todayKey = localDate(today);
    const currentStartTime = localBoundary(currentStart);
    const endTime = localBoundary(today, true);

    const [{ data: business, error: businessError }, deals, staffRows, invoices, payments, wonEvents] = await Promise.all([
      db.from('businesses').select('base_currency').eq('id', businessId).maybeSingle(),
      readPages<Row>(
        (from, to) => db.from('deals')
          .select('id,owner_id,stage,created_at')
          .eq('business_id', businessId)
          .order('id', { ascending: true })
          .range(from, to),
        signal,
      ),
      readPages<Row>(
        (from, to) => db.from('staff')
          .select('id,full_name,name,role,job_title,department,active')
          .eq('business_id', businessId)
          .eq('active', true)
          .order('id', { ascending: true })
          .range(from, to),
        signal,
      ),
      readPages<Row>(
        (from, to) => db.from('invoices')
          .select('id,status,total,balance,amount_paid,due_date')
          .eq('business_id', businessId)
          .order('id', { ascending: true })
          .range(from, to),
        signal,
      ),
      readPages<Row>(
        (from, to) => db.from('payments')
          .select('id,amount,refunded_amount,date,invoice_id,status,currency')
          .eq('business_id', businessId)
          .not('invoice_id', 'is', null)
          .in('status', ['successful', 'paid', 'completed', 'success', 'partially_refunded'])
          .gte('date', previousStartKey)
          .lte('date', todayKey)
          .order('date', { ascending: true })
          .order('id', { ascending: true })
          .range(from, to),
        signal,
      ),
      readPages<Row>(
        (from, to) => db.from('business_events')
          .select('id,occurred_at,payload')
          .eq('business_id', businessId)
          .eq('event_type', 'DealWon')
          .gte('occurred_at', currentStartTime)
          .lte('occurred_at', endTime)
          .order('occurred_at', { ascending: true })
          .order('id', { ascending: true })
          .range(from, to),
        signal,
      ),
    ]);
    if (businessError || !business) {
      throw new Error(businessError?.message || 'Business currency settings are unavailable');
    }
    const baseCurrency = String(business.base_currency ?? '').trim().toUpperCase();
    if (!/^[A-Z]{3}$/.test(baseCurrency)) {
      throw new Error('The business base currency is invalid; payment totals are unavailable');
    }

    const openDeals = deals.filter((deal) => !isWon(deal.stage) && !isLost(deal.stage));
    const wonEventsByDay = new Map<string, number>();
    for (const event of wonEvents) {
      const key = dayKey(event.occurred_at);
      if (key) wonEventsByDay.set(key, (wonEventsByDay.get(key) ?? 0) + 1);
    }

    const createdByDay = new Map<string, number>();
    const previousCreatedByDay = new Map<string, number>();
    for (const deal of deals) {
      const key = dayKey(deal.created_at);
      if (!key) continue;
      if (key >= currentStartKey && key <= todayKey) {
        createdByDay.set(key, (createdByDay.get(key) ?? 0) + 1);
      } else if (key >= previousStartKey && key < currentStartKey) {
        previousCreatedByDay.set(key, (previousCreatedByDay.get(key) ?? 0) + 1);
      }
    }

    const volume: DayPoint[] = Array.from({ length: range }, (_, index) => {
      const key = localDate(addDays(currentStart, index));
      return {
        date: key,
        created: createdByDay.get(key) ?? 0,
        closed: wonEventsByDay.get(key) ?? 0,
        previousCreated: previousCreatedByDay.get(localDate(addDays(previousStart, index))) ?? 0,
      };
    });

    const staffLoad: StaffLoad[] = (staffRows as Row[])
      .map((person) => {
        const id = String(person.id ?? '');
        const owned = openDeals.filter((deal) => String(deal.owner_id ?? '') === id).length;
        return {
          id,
          name: String(person.full_name || person.name || 'Team member'),
          role: String(person.job_title || person.role || 'Team member'),
          team: String(person.department || 'Unassigned'),
          open: owned,
        };
      })
      .filter((person) => person.id);

    const pipelineCounts = new Map<string, number>();
    for (const deal of openDeals) {
      const stage = String(deal.stage || 'Unknown');
      pipelineCounts.set(stage, (pipelineCounts.get(stage) ?? 0) + 1);
    }

    const todayDate = todayKey;
    let overdueInvoices = 0;
    let overdueAmount = 0;
    let paidCount = 0;
    let dueCount = 0;
    for (const invoice of invoices) {
      const bucket = invoiceStatusBucket(invoice, todayDate);
      if (bucket === 'paid') {
        paidCount += 1;
      } else if (bucket === 'overdue') {
        overdueInvoices += 1;
        overdueAmount += outstandingInvoiceBalance(invoice);
      } else if (bucket === 'due') {
        dueCount += 1;
      }
    }

    const collections = summarizePaymentCollections(
      payments,
      baseCurrency,
      currentStartKey,
      previousStartKey,
      todayKey,
    );

    return {
      baseCurrency,
      ...collections,
      openDeals: openDeals.length,
      wonInRange: wonEvents.length,
      overdueInvoices,
      overdueAmount,
      collected,
      collectedPrev,
      volume,
      load: staffLoad,
      pipeline: [...pipelineCounts.entries()].map(([stage, count]) => ({ stage, count })),
      invoiceStatus: [
        { status: 'paid', count: paidCount },
        { status: 'due', count: dueCount },
        { status: 'overdue', count: overdueInvoices },
      ],
    };
  };
}
