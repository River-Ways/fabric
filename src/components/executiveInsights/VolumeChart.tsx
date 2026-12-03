import type { DayPoint } from '../../lib/executiveInsights/types';

interface Props {
  points: DayPoint[];
}

const WIDTH = 720;
const HEIGHT = 220;
const PAD = { left: 34, right: 14, top: 16, bottom: 30 };

function pathFor(values: number[], max: number): string {
  if (!values.length) return '';
  const innerWidth = WIDTH - PAD.left - PAD.right;
  const innerHeight = HEIGHT - PAD.top - PAD.bottom;
  return values.map((value, index) => {
    const x = PAD.left + (values.length === 1 ? innerWidth / 2 : (index / (values.length - 1)) * innerWidth);
    const y = PAD.top + innerHeight - (value / max) * innerHeight;
    return `${index === 0 ? 'M' : 'L'} ${x.toFixed(2)} ${y.toFixed(2)}`;
  }).join(' ');
}

export function VolumeChart({ points }: Props) {
  if (!points.length) {
    return <p className="eci__empty">No deal activity in this period.</p>;
  }

  const max = Math.max(1, ...points.flatMap((point) => [point.created, point.closed, point.previousCreated]));
  const createdPath = pathFor(points.map((point) => point.created), max);
  const wonPath = pathFor(points.map((point) => point.closed), max);
  const previousPath = pathFor(points.map((point) => point.previousCreated), max);
  const innerHeight = HEIGHT - PAD.top - PAD.bottom;
  const innerWidth = WIDTH - PAD.left - PAD.right;
  const xAt = (index: number) => PAD.left + (points.length === 1 ? innerWidth / 2 : (index / (points.length - 1)) * innerWidth);
  const yAt = (value: number) => PAD.top + innerHeight - (value / max) * innerHeight;
  const labelIndexes = [...new Set([0, Math.floor((points.length - 1) / 2), points.length - 1])];

  return (
    <div className="eci__chart-wrap">
      <svg
        className="eci__chart"
        viewBox={`0 0 ${WIDTH} ${HEIGHT}`}
        role="img"
        aria-label="Daily new deals, deals entered Won, and new deals in the preceding period"
      >
        {[0, 0.5, 1].map((fraction) => {
          const y = PAD.top + innerHeight * fraction;
          return <g key={fraction}>
            <line x1={PAD.left} x2={WIDTH - PAD.right} y1={y} y2={y} className="eci__gridline" />
            <text x={PAD.left - 9} y={y + 4} textAnchor="end" className="eci__axis">{Math.round(max * (1 - fraction))}</text>
          </g>;
        })}
        <path d={previousPath} className="eci__line eci__line--previous" />
        <path d={wonPath} className="eci__line eci__line--won" />
        <path d={createdPath} className="eci__line eci__line--created" />
        {points.map((point, index) => (
          <g key={point.date}>
            <circle cx={xAt(index)} cy={yAt(point.created)} r="3.5" className="eci__dot eci__dot--created">
              <title>{point.date}: {point.created} new deals</title>
            </circle>
            <circle cx={xAt(index)} cy={yAt(point.closed)} r="3" className="eci__dot eci__dot--won">
              <title>{point.date}: {point.closed} deals entered Won</title>
            </circle>
          </g>
        ))}
        {labelIndexes.map((index) => (
          <text key={points[index].date} x={xAt(index)} y={HEIGHT - 8} textAnchor="middle" className="eci__axis">
            {points[index].date.slice(5)}
          </text>
        ))}
      </svg>
    </div>
  );
}
