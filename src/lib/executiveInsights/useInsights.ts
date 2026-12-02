import { useCallback, useEffect, useState } from 'react';
import type { InsightsFetcher, Range, RawInsights } from './types';

interface State {
  raw?: RawInsights;
  dataRange?: Range;
  scopeKey?: string;
  loading: boolean;
  error?: string;
}

export function useInsights(range: Range, fetcher: InsightsFetcher, scopeKey: string) {
  const [state, setState] = useState<State>({ loading: true });
  const [nonce, setNonce] = useState(0);

  useEffect(() => {
    const controller = new AbortController();
    const sameScope = state.scopeKey === scopeKey;

    setState((current) => ({
      ...(sameScope ? { raw: current.raw, dataRange: current.dataRange } : {}),
      scopeKey,
      loading: true,
    }));

    fetcher(range, controller.signal)
      .then((raw) => {
        if (!controller.signal.aborted) {
          setState({ raw, dataRange: range, scopeKey, loading: false });
        }
      })
      .catch((error: unknown) => {
        if (controller.signal.aborted) return;
        setState((current) => ({
          ...(current.scopeKey === scopeKey
            ? { raw: current.raw, dataRange: current.dataRange }
            : {}),
          scopeKey,
          loading: false,
          error: error instanceof Error ? error.message : 'Could not load business insights',
        }));
      });

    return () => controller.abort();
    // state is intentionally excluded: changing fetch state must not restart the request.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [range, fetcher, scopeKey, nonce]);

  const reload = useCallback(() => setNonce((value) => value + 1), []);
  const sameScope = state.scopeKey === scopeKey;

  return {
    raw: sameScope ? state.raw : undefined,
    dataRange: sameScope ? state.dataRange : undefined,
    loading: state.loading || !sameScope,
    error: sameScope ? state.error : undefined,
    isStale: sameScope && state.raw !== undefined && (state.dataRange !== range || state.error !== undefined),
    reload,
  };
}
