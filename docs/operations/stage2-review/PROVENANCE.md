# Stage 2 review package — provenance

**Candidate:** the six commits below, on top of `origin/main`.
**Status:** prepared for independent review. **Not pushed. Not merged. Not deployed.**
**No production authority is expanded by this package.**

Every hash here is the full 40-character object id. Abbreviated hashes are not sufficient
for exact-SHA certification, so none are used as evidence anywhere in this file.

## 1. Base and head

| | |
|---|---|
| Review base (`origin/main` at package time) | `ee853666ec98fde08273db0f83dad35f6829b227` |
| Candidate head | `5e74db26684200c99dc88253c4aea1cc3525d020` |
| Commits | 6 |
| Files changed | 21 |
| Insertions / deletions | 8414 / 31 |

## 2. The six commits — full SHA, tree, parent

| # | Full commit | Tree | Parent | Subject |
|---|---|---|---|---|
| A — assessment | `7789d32db5dcd2379ca76cbbe48c4a814d97d1fd` | `25d92df52a4448c79fe4b787adcfc31b1dccf120` | `ee853666ec98fde08273db0f83dad35f6829b227` | docs(ops): Platform Command Centre comprehensiveness assessment — docs only |
| B — Stage 1 authority | `016935012256b9af286006356cec44c4e22a8dbd` | `4e5dab0e956ae50757c2723e36578fc0d27a1189` | `7789d32db5dcd2379ca76cbbe48c4a814d97d1fd` | feat(platform): scoped workforce authority for the command centre (Stage 1) — migration + closure + suite 65 + CI wiring |
| C — Stage 1 fixture move | `381cc60580bb766427661d6359634780eb44ba4e` | `db0bb5c3e8d2e67f7bee5773fa57c8b8a300fc68` | `016935012256b9af286006356cec44c4e22a8dbd` | test(platform): move the closeout fixture onto scoped authority — test-only follow-up |
| D — Stage 2 workforce panel | `31a5cf2c6cff3ea03067350304503e297d7951cf` | `5a91494288cc9341d0086f50de63d4754fca7e68` | `381cc60580bb766427661d6359634780eb44ba4e` | feat(platform): workforce panel and delegated console access (Stage 2) — migration + closure + UI + suite 66 + CI wiring |
| E — Stage 2 delivery record | `5a5835c4775c7652814641ea3475a98910b04f36` | `5718b30e75ab34cb1632af2dd47b29b5ff2eb6a3` | `31a5cf2c6cff3ea03067350304503e297d7951cf` | docs(platform): Stage 2 delivery notes and session record — docs only |
| F — constitution + state boundary | `5e74db26684200c99dc88253c4aea1cc3525d020` | `2efcf1c616b0f88ee534abc2e5889957f8774754` | `5a5835c4775c7652814641ea3475a98910b04f36` | docs+test(platform): permanent authority constitution and the five-state boundary — constitution + suite 67 + CI wiring |

The owner's instruction referred to five commits. That was correct at the time: commits
A–E. Commit F was added in direct response to the same instruction — it makes the two
architectural rules permanent (Article I and II) and tests the five-state boundary the
owner asked to see tested. It is listed separately and plainly so the count is not a
surprise at review time.

## 3. Complete diff

| | |
|---|---|
| Command | `git diff --full-index ee853666ec98fde08273db0f83dad35f6829b227..5e74db26684200c99dc88253c4aea1cc3525d020` |
| Artifact | `.artifacts/stage2-review/FULL_DIFF.patch` (generated, not committed) |
| Size | 597,383 bytes · 8,926 lines |
| SHA-256 of the artifact | `016ff98ac97aa04a6f76cfebb733a803960c4aaf8d141cf3559f0315b5ca6712` |

The patch is generated, not committed, so the repository holds no second copy of its own
diff. Reproduce it with the command above; if your git version produces different hunk
context, compare the `index` lines and the file list rather than the bytes, and rely on
the commit ids as the authority.

Per-commit diffs:

```
git show 016935012256b9af286006356cec44c4e22a8dbd
git show 381cc60580bb766427661d6359634780eb44ba4e
git show 31a5cf2c6cff3ea03067350304503e297d7951cf
git show 5a5835c4775c7652814641ea3475a98910b04f36
git show 5e74db26684200c99dc88253c4aea1cc3525d020
git show 7789d32db5dcd2379ca76cbbe48c4a814d97d1fd
```

## 4. What is NOT included, deliberately

* No migration applied to any live database.
* No push to `main`, no merge, no deployment, no production migration.
* No modification of the Stage 1 or Stage 2 evidence. `tests/database/65_…` and
  `66_…` are byte-identical to the state the owner reviewed; the state-boundary work is a
  separate file (`67_…`) so the assertion counts already quoted stay valid.
* The generated contract manifest is committed because the CI governance gate compares it
  to git HEAD; regenerating it produces a byte-identical file.

## 5. How to regenerate this table (it is deliberately reproducible)

```
git log --reverse --format='%H|%T|%P|%s' \
  ee853666ec98fde08273db0f83dad35f6829b227..review/stage-2/v1
```

The table in §2 was generated immediately before this document was committed, so a
regeneration from the tag yields **one additional row** — the documentation commit that
contains the file you are reading. That is not drift; it is the document describing itself.
The authoritative head is the annotated tag:

```
git rev-parse 'review/stage-2/v1^{commit}'   # commit
git rev-parse 'review/stage-2/v1^{tree}'     # tree
git rev-parse 'review/stage-2/v1^{commit}^'  # parent
```

## 6. Review ref

Prepared locally as branch `review/stage-2-workforce-delegation` at
`5e74db26684200c99dc88253c4aea1cc3525d020`. Publishing it is a separate, explicitly approved action:

```
git push origin review/stage-2-workforce-delegation
```

Until that command is approved and run, the candidate exists only in this working copy.
