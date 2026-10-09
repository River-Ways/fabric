# Handoff: event-bus duplicate-processing fix (ready to push)

Branch: `fix/event-bus-duplicate-processing` — ahead of `origin/main` (`5b4c3c1`)
by 3 commits. Blocked only by the `GITHUB_TOKEN` returning 401 (expired,
account-level; the same condition recorded in the task tracker). Nothing else is
outstanding — the work itself is complete and verified.

## Commits

- `6000c55` fix(events): serialize business-event dispatch so side effects apply once
- `4b9fc08` docs(benchmark): record Huly source-level findings + the two gaps it surfaced
- (this file) docs(ops): handoff for the event-bus fix

## To finish

```
export GITHUB_TOKEN=<refreshed>
git remote set-url origin https://${GITHUB_TOKEN}@github.com/akinsify00511-cpu/fabric.git
git push -u origin fix/event-bus-duplicate-processing
# then open the PR against main
```

## Verification already done

All 11 gates PASS on this branch: typecheck, lint, test:unit, build,
governance:contracts (RELEASE APPROVED, 0 blocking), governance:security,
governance:standalone, brand, design, codebase-closure, harness.

- Migration replay: **425/425 applied, 0 failed**.
- Race proof (true two-backend overlap, `pg_sleep(2)` handler):
  **2 invocations on main / 1 invocation with the fix**.
- `tests/database/14_event_bus_duplicate_processing.sql`: 4/4 assertions PASS.
- Both tests wired into `.github/workflows/schema-drift.yml`.
- Contract manifest regenerated and deterministic (identical md5 on re-run).
