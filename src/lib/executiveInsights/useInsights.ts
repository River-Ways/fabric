import { useCallback, useEffect, useRef, useState } from 'react';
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
  const lastScopeRef = useRef<string | undefined>(undefined);

  useEffect(() => {
    const controller = new AbortController();
    const sameScope = lastScopeRef.current === scopeKey;
    lastScopeRef.current = scopeKey;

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
