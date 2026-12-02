import { useMemo, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { formatCurrency } from '../../lib/format';
import { supabase } from '../../lib/supabase';
import { buildInsights, BUSY, OVER_CAPACITY, suggestRebalance, formatKpi } from '../../lib/executiveInsights/buildInsights';
import { makeSupabaseFetcher } from '../../lib/executiveInsights/supabaseFetcher';
import { useInsights } from '../../lib/executiveInsights/useInsights';
import type { Range, StatusBar } from '../../lib/executiveInsights/types';
import { VolumeChart } from './VolumeChart';
import './executiveInsights.css';

const RANGES: Range[] = [7, 14, 30];

function StatusCard({ bar, onOpen }: { bar: StatusBar; onOpen: (path: string) => void }) {
  const visible = bar.segments.filter((segment) => segment.count > 0);
  const total = visible.reduce((sum, segment) => sum + segment.count, 0);
  return (
    <section className="eci__card">
      <header className="eci__card-head">
        <h3 className="eci__title">{bar.title}</h3>
        <button type="button" className="eci__link" onClick={() => onOpen(bar.to)}>Open</button>
      </header>
      {total === 0 ? <p className="eci__empty">No records to show.</p> : (
        <>
          <div className="eci__status" role="img" aria-label={`${bar.title}: ${visible.map((item) => `${item.count} ${item.label}`).join(', ')}`}>
            {visible.map((item) => (
              <span
                key={item.key}
                className={`eci__segment eci__segment--${item.tone}`}
                style={{ flex: item.count }}
              >{item.count}</span>
            ))}
          </div>
          <ul className="eci__list">
            {visible.map((item) => <li key={item.key}><span>{item.label}</span><b>{item.count}</b></li>)}
          </ul>
        </>
      )}
    </section>
  );
}

export function ExecutiveInsightsPanel({ businessId }: { businessId?: string }) {
  const navigate = useNavigate();
  const [range, setRange] = useState<Range>(14);
  const fetcher = useMemo(
    () => businessId ? makeSupabaseFetcher(supabase, businessId) : async () => { throw new Error('An active business is required'); },
    [businessId],
  );
  const { raw, dataRange, loading, error, isStale, reload } = useInsights(range, fetcher, businessId ?? 'no-business');
  const data = useMemo(
    () => raw && dataRange === range ? buildInsights(raw, range) : null,
    [raw, dataRange, range],
  );
  const suggestions = useMemo(() => data ? suggestRebalance(data.load) : [], [data]);
  const sortedLoad = useMemo(() => data ? [...data.load].sort((a, b) => b.open - a.open) : [], [data]);
  const maxOpen = Math.max(OVER_CAPACITY, ...sortedLoad.map((person) => person.open));

  return (
    <section className="eci" aria-labelledby="eci-heading" aria-busy={loading}>
      <header className="eci__header">
        <div>
          <h2 id="eci-heading" className="eci__title">Executive insights</h2>
          <p className="eci__subtle">Live business signals · sourced from your tenant-scoped records</p>
        </div>
        <div className="eci__ranges" role="group" aria-label="Insights reporting range">
          {RANGES.map((item) => (
            <button key={item} type="button" aria-pressed={item === range} onClick={() => setRange(item)}>
              {item} days
            </button>
          ))}
        </div>
      </header>

      {error && (
        <div className="eci__notice" role="alert">
          Insights could not be loaded. {error}
          <button type="button" className="eci__link ml-2" onClick={reload}>Try again</button>
        </div>
      )}
      {isStale && <p className="eci__notice" role="status">Refreshing for the selected range. Previous-range data is not shown as current.</p>}
      {!businessId && <p className="eci__notice" role="status">Select an active business to view its insights.</p>}

      {!data && loading && (
        <div className="eci__kpis" aria-hidden="true">
          {Array.from({ length: 4 }, (_, index) => <div key={index} className="eci__skeleton" />)}
        </div>
      )}

      {data && (
        <>
          <div className="eci__kpis" aria-label="Key business metrics">
            {data.kpis.map((kpi) => (
              <button key={kpi.id} type="button" className="eci__kpi" onClick={() => navigate(kpi.to)}>
                <span className="eci__kpi-label">{kpi.label}</span>
                <strong className="eci__kpi-value">{formatKpi(kpi)}</strong>
                <span className="eci__kpi-note">{kpi.note}</span>
              </button>
            ))}
          </div>

          {!data.hasActivity && <p className="eci__notice">No activity has been recorded in this reporting period.</p>}

          <div className="eci__grid">
            <section className="eci__card">
              <header className="eci__card-head">
                <div>
                  <h3 className="eci__title">Deal activity</h3>
                  <p className="eci__subtle">New deals and deals entering Won, compared with new deals in the preceding period.</p>
                </div>
                <button type="button" className="eci__link" onClick={() => navigate('/app/crm')}>Open CRM</button>
              </header>
              <VolumeChart points={data.volume} />
              <ul className="eci__legend">
                <li><span><i className="eci__swatch" />New deals</span></li>
                <li><span><i className="eci__swatch eci__swatch--won" />Deals entered Won</span></li>
                <li><span><i className="eci__swatch eci__swatch--previous" />New deals · previous period</span></li>
              </ul>
            </section>
            <div className="eci__stack">
              {data.bars.map((bar) => <StatusCard key={bar.id} bar={bar} onOpen={navigate} />)}
            </div>
          </div>

          <div className="eci__grid">
            <section className="eci__card">
              <header className="eci__card-head">
                <div>
                  <h3 className="eci__title">Deal workload</h3>
                  <p className="eci__subtle">Open deals by active staff member. Five or more is a review threshold, not a measured capacity limit.</p>
                </div>
              </header>
              {sortedLoad.length === 0 ? <p className="eci__empty">No active staff or owned open deals to display.</p> : (
                <ul className="eci__workload">
                  {sortedLoad.map((person) => {
                    const tone = person.open >= OVER_CAPACITY ? 'bad' : person.open >= BUSY ? 'warn' : 'ok';
                    return (
                      <li key={person.id} className="eci__person">
                        <span className="eci__person-name" title={person.name}>
                          {person.name}<small className="eci__person-role">{person.role}</small>
                        </span>
                        <span className="eci__track"><i data-tone={tone} style={{ transform: `scaleX(${person.open / maxOpen})` }} /></span>
                        <button
                          type="button"
                          className="eci__count"
                          aria-label={`Open ${person.open} deals owned by ${person.name}`}
                          onClick={() => navigate(`/app/crm?owner=${encodeURIComponent(person.id)}`)}
                        >{person.open}</button>
                      </li>
                    );
                  })}
                </ul>
              )}
            </section>
            <section className="eci__card">
              <header className="eci__card-head">
                <div>
                  <h3 className="eci__title">Workload review drafts</h3>
                  <p className="eci__subtle">Heuristic suggestions only. No deal ownership is changed here.</p>
                </div>
              </header>
              {suggestions.length === 0 ? <p className="eci__empty">No same-department workload imbalance met the review threshold.</p> : (
                <ul className="eci__list">
                  {suggestions.map((suggestion) => (
                    <li key={suggestion.id} className="items-start">
                      <span>{suggestion.evidence} Suggested review: {suggestion.count} deal(s).</span>
                      <button type="button" className="eci__link shrink-0" onClick={() => navigate('/app/organization')}>Review</button>
                    </li>
                  ))}
                </ul>
              )}
            </section>
          </div>

          <p className="eci__subtle mt-3">
            Financial collection is based on successful invoice-linked payment records, net of recorded refunds. Overdue invoice totals use current invoice status and outstanding balance; they are not a historical period-end snapshot.
          </p>
        </>
      )}
    </section>
  );
}
