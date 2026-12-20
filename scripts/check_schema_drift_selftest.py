#!/usr/bin/env python3
"""
Self-test for the schema-drift detector's reference extraction.

The gate exists to prove that every frontend Supabase reference has a backing
migration. It cannot prove anything it cannot see, so the extraction itself is
tested here: zero-argument and parameterised RPC calls, single/double quotes,
backticks and multi-line calls, plus tables and storage buckets.

This exists because the original pattern required `)` immediately after the
RPC name, which silently excluded every parameterised call (27 of 264
references were checked while the gate reported "0 drift").

Usage:
  python3 scripts/check_schema_drift_selftest.py
"""

import os
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from check_schema_drift import extract_frontend_references  # noqa: E402

FIXTURE = """
const zeroArg = supabase.rpc('zero_arg')
const withArgs = supabase.rpc('with_args', { p_one: 1 })
const doubleQuoted = supabase.rpc("double_quoted", { p_two: 2 })
const backticked = supabase.rpc(`backticked`)
const multiLine = supabase.rpc(
  'multi_line',
  { p_three: 3 },
)
const chained = supabase.rpc('chained', { p: 1 }).then((r) => r)
const table = supabase.from('contacts').select('*')
const bucket = supabase.storage.from('documents').upload(path, file)
const unrelated = fetch('/rest/v1/rpc/not_a_reference')
"""

EXPECTED_RPCS = {'zero_arg', 'with_args', 'double_quoted', 'backticked', 'multi_line', 'chained'}
EXPECTED_TABLES = {'contacts'}
EXPECTED_BUCKETS = {'documents'}


def main() -> int:
    with tempfile.TemporaryDirectory() as tmp:
        nested = os.path.join(tmp, 'pages')
        os.makedirs(nested)
        with open(os.path.join(nested, 'sample.tsx'), 'w', encoding='utf-8') as handle:
            handle.write(FIXTURE)

        tables, rpcs, buckets = extract_frontend_references(tmp)

    failures = []
    if set(rpcs) != EXPECTED_RPCS:
        failures.append(f'RPC extraction: expected {sorted(EXPECTED_RPCS)}, got {sorted(rpcs)}')
    if set(tables) != EXPECTED_TABLES:
        failures.append(f'Table extraction: expected {sorted(EXPECTED_TABLES)}, got {sorted(tables)}')
    if set(buckets) != EXPECTED_BUCKETS:
        failures.append(f'Bucket extraction: expected {sorted(EXPECTED_BUCKETS)}, got {sorted(buckets)}')

    if failures:
        for failure in failures:
            print(f'FAIL: {failure}')
        return 1

    print(f'PASS: extraction sees {len(rpcs)} RPC calls (including parameterised and multi-line), '
          f'{len(tables)} table and {len(buckets)} bucket')
    return 0


if __name__ == '__main__':
    sys.exit(main())
