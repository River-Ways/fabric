# G1 — INDEPENDENT VERIFICATION PROTOCOL

**Given to the verifier BEFORE the migration is applied.** The expected outcomes
below are pre-registered, so the verifier is not asked to judge a result after
seeing it.

**Artifact:** `supabase/migrations/20261008200000_shadowed_schema_column_repair.sql`
**SHA-256:** `848a148c322f18dfb8b4d84264a11f33a08a7acb73499882b0f236e9c933b930`
**Repo commit:** `382db54`

---

## 1. Roles

| Responsibility | Owner | May not be |
|---|---|---|
| Production approval | authorized change approver | the executor |
| Migration execution | designated executor | the approver |
| Post-application verification | **independent verifier** | **the executor** |
| Final closure | approver, on the verifier's evidence | the executor |

If no independent verifier is available, the result stays **applied —
verification pending**. It does not close.

## 2. What the verifier does first — capture the "before"

A migration that fixes a broken surface must be shown to have fixed it. Record
the pre-application state, or the "after" has no contrast:

```sql
select table_name, column_name
  from information_schema.columns
 where table_schema='public'
   and table_name in ('comments','activity_timeline','notification_preferences')
 order by 1,2;

select column_name from information_schema.columns
 where table_schema='public' and table_name='comments'
   and column_name in ('content','entity_type','entity_id','parent_id');
-- EXPECT BEFORE: 0 rows

select count(*) from information_schema.columns
 where table_schema='public' and table_name='notification_preferences'
   and column_name like 'sms\_%';
-- EXPECT BEFORE: 0

select id from storage.buckets where id='files';
-- EXPECT BEFORE: 0 rows
```

Record the outputs and the timestamp. If the "before" does not look broken, stop
and report INCONCLUSIVE — something is different from what was approved.

## 3. Schema verification — expected outcomes

Each query states what PASS looks like. A different number is a finding, not a
rounding error.

| # | Check | PASS |
|---|---|---|
| S1 | `comments` has `content, content_html, entity_type, entity_id, parent_id, depth, mentions, reactions, is_edited, is_deleted, edited_at, updated_at, user_id` | **13 rows** |
| S2 | `activity_timeline` has `entity_type, entity_id, activity_type, title` | **4 rows** |
| S3 | `notification_preferences` has the six `sms_*` columns | **6** |
| S4 | `comment_attachments` exists with FKs to `businesses`, `comments`, `file_attachments` | **3 FKs** (plus `created_by` → `staff` = 4 total) |
| S5 | `storage.buckets` has `files` with `public = false` | **1 row, false** |
| S6 | `storage.objects` policies for bucket `files` | **4** |
| S7 | RLS enabled on all four tables | **4 × true** |
| S8 | `sanitize_comment_mentions` and `notify_comment_mentions` exist, `prosecdef = true`, `proconfig` contains `search_path=public` | **2 rows, all true** |
| S9 | Both trigger functions have no client EXECUTE | `has_function_privilege('authenticated', …)` = **false** for both |
| S10 | Triggers `trg_sanitize_comment_mentions` and `trg_notify_comment_mentions` on `comments` | **2** |

## 4. Behavioural verification — expected outcomes

Run as a real user against the production schema. **Do not create test data in
production**: use an existing business you belong to, and delete anything you
create.

| # | Step | PASS |
|---|---|---|
| B1 | Open a record that shows the comments panel | the panel loads; no `42703`, no `PGRST205`, no empty state caused by an error |
| B2 | Post a comment | appears immediately and survives a reload |
| B3 | Edit it | the edited text persists after reload; `is_edited` is true |
| B4 | Reply to it (thread) | the reply renders nested under the parent |
| B5 | Delete it | disappears and stays gone after reload |
| B6 | Attach a file to a comment | upload completes; the attachment appears; the signed URL opens the file |
| B7 | Open notification preferences and save | save succeeds; reload shows the saved values |
| B8 | Mention a colleague | the colleague receives one notification; a duplicate mention still yields one |

B6 is the one most likely to fail while the schema looks perfect: the `files`
bucket and the four storage policies are new surface, and the path convention
(`<business_id>/comments/<comment_id>/…`) must match the policy's
`split_part(name,'/',1)` test.

## 5. Security verification

**Production checks are read-only.** The negative write-path tests were executed
in the isolated harness (`tests/database/55_comment_mention_isolation.sql`,
PostgreSQL 15.20, six assertions, negative control included). Do not reproduce
them in production by creating fixtures.

| # | Check | PASS |
|---|---|---|
| X1 | `comments` policies reference `get_current_staff()` | the four policies do |
| X2 | No policy on `comments` uses `business_id IN (SELECT id FROM businesses)` | **0 occurrences** — that pattern was a cross-tenant leak in this repo |
| X3 | `comment_attachments` insert policy requires the comment and file to belong to the same business | present in the policy expression |
| X4 | As a member of business A, select comments for a known business B entity | **0 rows** |
| X5 | Notification rows created by B2/B8 carry the author's `business_id` | yes |

## 6. Evidence the verifier must produce

- exact migration hash observed at application time;
- every command run, with timestamps;
- every output, verbatim — including failures;
- for each of S1–S10, B1–B8, X1–X5: PASS / FAIL / NOT RUN with the observed value;
- any deviation from this protocol, and why.

## 7. Closure rule

| Verdict | Meaning |
|---|---|
| **PASS** | every schema check matches, every behavioural step works, no security regression, evidence complete |
| **FAIL** | any check fails — the migration is reverted or a corrective migration is prepared; do not close |
| **INCONCLUSIVE** | evidence incomplete, or a check could not be run; stays open |
| **APPLIED — VERIFICATION PENDING** | the migration ran but no independent verifier has reported. **Not closed.** |

A clean `psql` exit code is none of these. The migration applying is the start of
verification, not its result.

## 8. Sign-off

| Field | Value |
|---|---|
| Verifier (name / role) | ______________________ |
| Independent of the executor | ☐ |
| Hash observed | ______________________ |
| Schema S1–S10 | ___ / 10 |
| Behaviour B1–B8 | ___ / 8 |
| Security X1–X5 | ___ / 5 |
| Verdict | ☐ PASS  ☐ FAIL  ☐ INCONCLUSIVE |
| Date | ______________________ |

Approver accepts the verifier's evidence: ______________________
