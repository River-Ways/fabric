# Remediation evidence — preserved change set, 2026-12-17

Status: **uncommitted, unpushed, independently unreviewed.** Every exit code
below is from an author-run command. None of it is certification.

## A. Repository identity

| Worktree | Branch | HEAD |
|---|---|---|
| `/workspace/project/fabric` | `main` | `ee853666ec98fde08273db0f83dad35f6829b227` |
| `/workspace/project/avenize-closeout` | `closeout/security-invariants-gate` | same |
| `/workspace/project/avenize-brand` | `closeout/brand-reconciliation` | same |
| `/workspace/project/avenize-ci` | `closeout/ci-security-hygiene` | same |

`HEAD == origin/main == ee853666e`; **0 commits ahead**. All remediation is
working-tree only.

**`ea1146e` does not exist in this repository** (`git cat-file -t` -> "Not a
valid object name"; 0 commits match across all fetched refs). This is not that
worktree. The remediation is built on `ee853666e`, which is the current
`origin/main` and the same base as the earlier B5/B6/authentication work.

## B. Changed-file inventory (47 files, 0 staged, 0 committed)

| Group | Modified | Added | Total |
|---|---|---|---|
| closeout | 11 | 2 | 13 |
| brand | 6 | 0 | 6 |
| ci-security | 26 | 2 | 28 |

Nothing is staged (`git diff --cached --stat` empty in all four worktrees).

## C. Fix evidence

### C1. Action pinning — 57 references, 27 unique

Root cause: mutable major tags allow a compromised upstream release to execute
in CI; one existing "pin" was 42 characters and therefore unresolvable.

| Check | Command | Exit | Result |
|---|---|---|---|
| Every `uses:` line well-formed | regex over `.github/**/*.yml` | 0 | 1 match, a backticked comment in `runner-probe.yml` |
| Every SHA exists upstream | `gh api repos/{repo}/commits/{sha}` x27 | 0 | **27/27 OK, 0 failures** |
| Malformed 42-char SHA | corrected to `ea165f8d65b6e75b540449e92b4886f43607fa02` | — | `ci.yml`, `agent-harness.yml` |
| Semgrep `github-actions-mutable-action-tag` | same packs as CI | 0 | 57 -> **0** |

Limitation: a valid SHA proves the ref resolves, not that the job executes.
Execution requires a runner; the account-level outage persists.

### C2. `safe_url.py` guard — 10 call sites

Root cause: `urlopen` accepted whatever an environment variable contained; a
mistyped value such as `file:///etc/passwd` was read and printed into a report.

| Check | Command | Exit | Result |
|---|---|---|---|
| Contract tests | `python3 -m unittest discover -s tests/python -v` | 0 | **13/13 OK** |
| Negative control | import patched module, call `_safe_urlopen("file:///etc/passwd")` | — | `ValueError: refusing non-HTTP(S) URL scheme: file` |
| Control for the control | unguarded `urlopen("file:///etc/hostname")` | — | **read 42 bytes** — the exposure the guard closes |
| Call sites guarded | `grep _safe_urlopen` | — | 6 files, 10 calls, 1 definition each |
| Import integrity | `python3 -m py_compile` x8 | 0 | OK |

Tests cover: https pass-through, http for local runs, uppercase scheme, query
preservation, `file:`, `ftp:`, `data:`, `javascript:`, scheme-relative,
empty, plain text, `http:///path`, and that the error names the scheme but not
the path.

### C3. Android backup

Root cause: `persistSession: true` stores the Supabase refresh token in WebView
`localStorage` (`src/lib/supabase.ts:19-26`); no Capacitor secure-storage plugin
is installed. With `allowBackup="true"` that token is eligible for Android cloud
backup and device transfer.

Diff: one attribute.
```
-        android:allowBackup="true"
+        android:allowBackup="false"
```

| Check | Result |
|---|---|
| XML parse + attribute assert | `allowBackup = false`, `launchMode = singleTask`, `exported = true` |
| MobSFscan WARNING on `android/` | 1 -> **0** |
| Gradle/Android build | **NOT RUN** — no JDK, Gradle or SDK (`ANDROID_HOME` unset) |
| Device backup/restore/login/deep-link | **NOT RUN** |

`targetSdkVersion = 36` (declared); the two remaining MobSF ERRORs are false
positives gated on `targetSdk < 29`, caused by the scanner reading
`minSdkVersion = 24`.

### C4. Remaining Semgrep findings

79 -> 6. Three are `run-shell-injection` in the **frozen**
`cloudflare-production.yml` and were deliberately not touched. Three are
dispositioned: `exported_activity` (launcher activity must be exported),
`x-frame-options-misconfiguration` (value is `DENY`), `js-open-redirect`
(constant scheme/host/path with an encoded parameter).

A reduced count is not a safety proof; each disposition above names the code
that makes it inert.

### C5. Brand reconciliation

`index.html` title/meta/OG, the gate assertion and its summary line, three
constitution documents and one CSS header all state **The Home of Human
Progress**; "Business Operating System" is retained as the descriptive category
the gate requires. Brand gate exit 0, design gate exit 0, build exit 0,
1372/1372 tests.

### C6. B9 caller tracing

`useDbState` had one caller that discarded its result: `Shell.tsx` called the
hook on every `/app` mount, running a `business_events` probe whose value was
never read. Removed (import + call). `grep` -> 0 references; typecheck exit 0;
1379/1379 tests. Remaining callers (`ObserverView`, `MarketIndex`) render the
banner and are correct.

## D. Preserved earlier work

- **B5**: the six-assertion suite `tests/database/54_multi_business_membership.sql`
  is **not recoverable** from this repository — absent from all 911 branch tips
  and from 400-commit-deepened history on the three candidate branches; no
  commit message mentions it; `gh api commits?path=…` returns `[]`. The product
  fix `zzzz…_01_export_multi_business_authority.sql` does exist on 7 branches.
  Missing evidence: the file, its six assertions, its exit-0 log.
- **B6**: implementation complete, author-tested, independent review pending,
  not applied to production.
- **Authentication**: browser-tested locally (0 placeholder, 0 loopback,
  0 external requests across 4 routes); production unverified.

## E. Reviewer instructions

Patches: `/workspace/project/.artifacts/remediation/{01-closeout,02-brand,03-ci-security}.patch`
with `MANIFEST.json` (per-patch SHA-256, file lists, base commit).

The reviewer must independently: inspect the diffs; run `npm run test:unit`,
`npm run typecheck`, `npm run build`, both constitution gates, the Semgrep packs
and `python3 -m unittest discover -s tests/python`; verify the Android change on
a device or emulator; re-check the frozen comparison; and record failures.

Do not treat this document as the review.

## F. Operator blockers (not repository work)

1. Cloudflare production build variables (R-02) — read-only capture.
2. Production sign-in trace (R-01).
3. Authorization for the frozen `cloudflare-production.yml` (R-11).
4. Android SDK/JDK device verification (R-10).
5. An independent reviewer (R-14).
