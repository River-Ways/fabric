export function percentile(values, percentileValue) {
  if (!Array.isArray(values) || values.length === 0) throw new TypeError("values must be a non-empty array");
  if (!Number.isFinite(percentileValue) || percentileValue < 0 || percentileValue > 1) throw new RangeError("percentile must be between 0 and 1");
  const sorted = values.map(Number).filter(Number.isFinite).sort((a, b) => a - b);
  if (!sorted.length) throw new TypeError("values must contain finite numbers");
  const position = (sorted.length - 1) * percentileValue;
  const lower = Math.floor(position), upper = Math.ceil(position);
  if (lower === upper) return sorted[lower];
  return sorted[lower] + (sorted[upper] - sorted[lower]) * (position - lower);
}

export function summarize(values) {
  // Null means the browser did not expose this metric; Number(null) is 0,
  // so exclude absent values before numeric coercion or missing LCP/paint data
  // would be reported as a perfect zero-millisecond result.
  const valid = values
    .filter(value => value !== null && value !== undefined && value !== "")
    .map(Number)
    .filter(value => Number.isFinite(value) && value >= 0);
  if (!valid.length) return {samples: 0, p50_ms: null, p95_ms: null, min_ms: null, max_ms: null};
  return {
    samples: valid.length,
    p50_ms: Number(percentile(valid, 0.5).toFixed(2)),
    p95_ms: Number(percentile(valid, 0.95).toFixed(2)),
    min_ms: Number(Math.min(...valid).toFixed(2)),
    max_ms: Number(Math.max(...valid).toFixed(2))
  };
}
