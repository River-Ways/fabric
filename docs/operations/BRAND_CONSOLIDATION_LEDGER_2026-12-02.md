# BRAND & APPEARANCE CONSOLIDATION LEDGER — 2026-12-02

**Status:** inspection complete. **No brand PR was closed.** Consolidation has not
started.
**Scope:** 23 open PRs in the brand/design cluster.
**Baseline:** `main` @ `ee85366`.
**Authority:** owner decision — #842 (Obsidian + Electric Lime) is the leading
visual direction, not yet the declared canonical implementation.

---

## 0. Method and collection record

| Item | Value |
|---|---|
| Population query | `GET /pulls?state=open` paginated to exhaustion (100+100+36) |
| Cross-check | `search/issues?q=is:pr+is:open` → `total_count` |
| Retrieved | 236 records; `total_count` 236 — reconciled, 0 unreachable |
| Exclusions | 8 Dependabot branches (automated, out of scope) |
| Cluster selection | branch/title match on brand, token, design, editorial, redesign |
| Content read | file lists per PR; full blob trees per branch; token CSS read from 9 branches |
| Not read | rendered output, screenshots, per-component diffs for 13 of 23 PRs |

Every claim below is from file content fetched at the branch head SHA, not from a
PR description.

---

## 1. The decisive finding: no branch implements the appearance system

The directive requires user-selected accent colours, persistence at user scope,
and separation from workspace branding. Across all 23 brand PRs:

**Zero branches contain a theme or appearance provider.** The only files whose
paths matched `theme|appearance` were `src/styles/dark-theme-overrides.css` — a
CSS override sheet, not a provider. There is no `ThemeProvider`, no
`ThemeContext`, no `useAppearance`, no preference persistence, and no
user-scoped storage in any candidate.

| Capability | #842 | #784 | #751 | #705 | others |
|---|---|---|---|---|---|
| React appearance provider | no | no | no | no | no |
| User preference persistence | no | no | no | no | no |
| Separation from `BrandingContext` | no | no | no | no | no |
| Dark mode CSS | **no** | yes (`prefers-color-scheme`) | yes (`dark-theme-overrides.css`) | yes | mostly no |
| Token layer single-sourced | no | no | no | no | no |

So the brand decision selects a **palette**, not an architecture. The appearance
system has to be built; no branch supplies it. This is the single most important
thing the inspection produced, because it means "harvest #842" cannot be
mistaken for "deliver the appearance requirement".

---

## 2. Token fragmentation, measured

`--av-primary` definitions per branch, across the three token stylesheets:

| Ref | Definitions | Distinct values | Note |
|---|---|---|---|
| `main` | 4 | `#111111`, `var(--av-brand-navy)` | already conflicting |
| **#842** | 4 | `var(--av-brand-obsidian, #08070C)`, `var(--av-brand-navy)` | coherent palette, same fragmentation as main |
| #751 | 5 | `#171D20`, `var(--avenize-primary, #171D20)`, `var(--avenize-primary, #C6F36A)`, navy | worst value spread |
| #705 | 5 | `#171D20`, `var(--avenize-primary, #C6F36A)`, navy | same family as #751 |
| #784 | **8** | `#08070C`, `#C9FA00`, `var(--av-brand-obsidian)` | 6 of the 8 inside `avenize-brand-final.css` alone |
| #783 | **8** | identical to #784 | same implementation |
| #519 | 4 | `#111111`, navy, obsidian | October attempt |
| #607 | 4 | `#111111`, navy | "restore neon lime" but primary is black |
| #845 | 4 | obsidian family | token alignment only |

No branch achieves one definition. **Consolidating to a single `--av-primary` is
a prerequisite for every option, not a harvest item.**

---

## 3. Two different Electric Limes

The direction is named, but the value is not agreed:

| Lime | Branches | Where defined |
|---|---|---|
| `#C9FA00` | #842, #784, #783 | `--av-brand-lime` / `--av-accent` |
| `#C6F36A` | #751, #705 | `--av-accent`, `--av-accent-soft` |

`#C9FA00` is the brighter, more saturated value; `#C6F36A` is softer and greener.
They are not interchangeable: swapping one for the other changes every accent
surface. The owner decision named the direction, not the value — **`#C9FA00`
should be recorded as the canonical lime** if #842 leads, because #842 already
uses it.

---

## 4. #842 carries a live defect: a surviving gold accent

In #842, `src/styles/avenize-brand.css` still declares:

```
--av-accent:var(--av-brand-gold); --av-accent-soft:rgba(212,175,55,.12);
```

while `app-brand-overrides.css` in the same branch declares:

```
--av-accent: var(--av-brand-lime, #C9FA00);
```

The rendered accent therefore depends on stylesheet import order. An
"Obsidian + Electric Lime" branch that still ships a gold accent is not yet the
canonical implementation, and this is the concrete reason to treat #842 as a
candidate rather than a declaration.

The same shape appears in #751 (`--av-accent: var(--av-brand-gold)` alongside
`--av-accent-soft: rgba(198,243,106,.18)` — gold accent, lime soft tint).

---

## 5. Per-PR assessment

| PR | Files | Palette | Dark | Token defs | Unique value | Assessment |
|---|---|---|---|---|---|---|
| **#842** | 60 | obsidian `#08070C` + lime `#C9FA00` | **no** | 4 | coherent palette naming (`--av-brand-obsidian`/`--av-brand-lime`) | **leading candidate**; needs dark mode and the gold-accent fix |
| **#784** | 100 | obsidian + lime `#C9FA00` | yes | 8 | `prefers-color-scheme` dark block; 17 accent lines | **harvest source** for dark mode; do not adopt its token structure |
| #783 | 82 | identical to #784 | yes | 8 | near-duplicate of #784 | inspect for divergence from #784 only |
| **#751** | 100 | `#171D20` + lime `#C6F36A` | yes | 5 | `dark-theme-overrides.css` structure | **different palette** — harvest structure, not values |
| #705 | 100 | same family as #751 | yes | 5 | superseded by #751 | low priority |
| #659 | 100 | — | yes | — | November redesign line | low priority; superseded by #751/#705 |
| #676 | 100 | — | yes | — | November redesign line | low priority |
| #519 | 15 | obsidian/lime | no | 4 | earliest obsidian+lime attempt (Oct 16) | historical reference |
| #541 | 13 | — | no | — | follows #519 | historical reference |
| #607 | 51 | black primary | no | 4 | "restore neon lime" | contradictory; low value |
| #845 | 7 | obsidian family | no | 4 | token alignment only | **harvest** into #842 |
| #810 | 6 | — | no | — | Swiss-editorial refinements | harvest where compatible |
| #840 | 8 | — | no | — | brand constitution enforcement | harvest enforcement only |
| #744 | 7 | — | no | — | Hanken typography on static pages | independent; low risk |
| #755 | 6 | — | no | — | CSP + branding | independent |
| #854 | 5 | — | no | — | brand + attendance feedback | independent |
| #715, #704, #696, #623, #698, #655, #666 | 2–29 | — | — | — | design-system / skills / small fixes | inspect individually |

---

## 6. Recommended consolidation, in order

Nothing here is executed. No PR is closed by this document.

1. **Record the canonical palette as data**: obsidian `#08070C` primary, lime
   `#C9FA00` accent, from #842. One value each, named once.
2. **Consolidate `--av-primary` to a single definition** on `main` first. This is
   independent of which brand PR wins and unblocks all of them.
3. **Fix #842's gold accent** so `--av-accent` resolves to lime in every import
   order. Without this, the canonical branch renders gold.
4. **Harvest dark mode from #784** (`prefers-color-scheme` block) — #842 has none.
   Re-derive the values against the canonical palette; do not copy the block.
5. **Harvest #845 token alignment, #810 editorial refinements, #840 enforcement**
   into the canonical branch after 1–4.
6. **Build the appearance provider** — user accent, persistence at user scope,
   derived accessible foregrounds, feature-flagged with a safe default. No branch
   provides this; it is new work and it is the actual requirement.
7. Only then close the superseded brand PRs, each with the harvest commit linked.

**Sequencing note:** steps 2 and 6 touch `src/styles/*` and `BrandingContext`,
which 11 open PRs also touch. They must land before P3 module adoption, or every
module PR rebases onto a moving token layer.

---

## 7. What this document does not do

- It does not close, merge or rebase any brand PR.
- It does not certify #842. It records that #842 is the best palette candidate and
  that it currently renders gold in at least one import order.
- It does not assess rendered output. Thirteen of the 23 PRs were assessed from
  file content and file lists only; their per-component visual work is unread.

