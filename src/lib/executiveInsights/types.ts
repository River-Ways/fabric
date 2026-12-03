export type Range = 7 | 14 | 30;
export type KpiTone = 'ok' | 'warn' | 'bad';
export type SegmentTone = 'neutral' | 'ok' | 'warn' | 'bad';

export interface DayPoint {
  date: string;
  created: number;
  closed: number;
  previousCreated: number;
}

export interface StaffLoad {
  id: string;
  name: string;
  role: string;
  team: string;
  open: number;
}

export interface RawInsights {
  openDeals: number;
  wonInRange: number;
  overdueInvoices: number;
  overdueAmount: number;
  baseCurrency: string;
  collected: number;
  collectedPrev: number;
  collectedByCurrency: Record<string, number>;
  collectedPrevByCurrency: Record<string, number>;
  volume: DayPoint[];
  load: StaffLoad[];
  pipeline: Array<{ stage: string; count: number }>;
  invoiceStatus: Array<{ status: 'paid' | 'due' | 'overdue'; count: number }>;
}

export type InsightsFetcher = (range: Range, signal: AbortSignal) => Promise<RawInsights>;

export interface Kpi {
  id: string;
  label: string;
  value: number;
  format: 'number' | 'currency';
  currency?: string;
  note: string;
  tone: KpiTone;
  to: string;
}

export interface StatusSegment {
  key: string;
  label: string;
  count: number;
  tone: SegmentTone;
}

export interface StatusBar {
  id: string;
  title: string;
  segments: StatusSegment[];
  to: string;
}

export interface InsightsData {
  kpis: Kpi[];
  volume: DayPoint[];
  load: StaffLoad[];
  bars: StatusBar[];
  hasActivity: boolean;
}

export interface Suggestion {
  id: string;
  title: string;
  evidence: string;
  from: StaffLoad;
  to: StaffLoad;
  count: number;
  team: string;
}

