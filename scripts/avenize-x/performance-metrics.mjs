function isValidMeasurement(value) {
  return typeof value === "number" && Number.isFinite(value) && value >= 0;
}

export function percentile(values, percentileValue) {
  if (!Array.isArray(values) || values.length === 0) throw new TypeError("values must be a non-empty array");
  if (!Number.isFinite(percentileValue) || percentileValue < 0 || percentileValue > 1) throw new RangeError("percentile must be between 0 and 1");
  const sorted = values.filter(isValidMeasurement).sort((a, b) => a - b);
  if (!sorted.length) throw new TypeError("values must contain finite non-negative numbers");
  const position = (sorted.length - 1) * percentileValue;
  const lower = Math.floor(position), upper = Math.ceil(position);
  if (lower === upper) return sorted[lower];
  return sorted[lower] + (sorted[upper] - sorted[lower]) * (position - lower);
}

export function summarize(values) {
  // Browser APIs return null when a metric is unavailable. Accept only actual
  // finite non-negative numbers so null, booleans and numeric strings cannot
  // silently become misleading zero/one-millisecond observations.
  const valid = Array.isArray(values) ? values.filter(isValidMeasurement) : [];
  if (!valid.length) return {samples: 0, p50_ms: null, p95_ms: null, min_ms: null, max_ms: null};
  return {
    samples: valid.length,
    p50_ms: Number(percentile(valid, 0.5).toFixed(2)),
    p95_ms: Number(percentile(valid, 0.95).toFixed(2)),
    min_ms: Number(Math.min(...valid).toFixed(2)),
    max_ms: Number(Math.max(...valid).toFixed(2))
  };
}

export function isSuccessfulNavigation(status, error = null) {
  return !error && Number.isInteger(status) && status >= 200 && status < 400;
}

/** Permit main-frame navigation only within the explicitly measured origin. */
export function isAllowedMainFrameNavigation(url, expectedOrigin) {
  if (typeof url !== "string" || typeof expectedOrigin !== "string") return false;
  try { return new URL(url).origin === expectedOrigin; } catch { return false; }
}

export function paintMetric(entries, name, observedValue = null) {
  const entry = Array.isArray(entries)
    ? entries.find(candidate => candidate?.name === name && isValidMeasurement(candidate.startTime))
    : null;
  if (entry) return entry.startTime;
  return isValidMeasurement(observedValue) ? observedValue : null;
}

export function summarizeSuccessfulMeasurements(rows, key) {
  const successful = Array.isArray(rows) ? rows.filter(row => isSuccessfulNavigation(row?.status, row?.error)) : [];
  return summarize(successful.map(row => row?.[key]));
}
