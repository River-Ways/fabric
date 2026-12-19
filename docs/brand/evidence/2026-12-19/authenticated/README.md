# Authenticated surfaces — brand evidence

Captured by `scripts/capture-brand-surfaces.mjs`, which supplies a **fixture
session** to a local dev server. Reproduce with:

```
npm run dev                                   # separate terminal
node scripts/capture-brand-surfaces.mjs
```

## What this proves

The identity renders correctly on the product surfaces, in both themes, at
desktop and mobile, and a customer workspace cannot recolour it.

| Surface | Path |
|---|---|
| Dashboard | `/app` |
| Settings | `/app/settings` |
| Workspace branding | `/app/branding` |
| Owner onboarding | `/onboarding` (signed in, no membership) |
| Invited-member welcome | `/join/<token>` |
| Business switching | `/app` with two accessible businesses |
| Signed out | `/app` with no session |

`desk-*` = 1440×900. `mob-*` = 390×844.

## What this does NOT prove

These are **fixture-driven renders, not a live session**. The payloads are
shaped to the queries the components issue; they are not copied from
production. Nothing here says anything about real data, RLS, or a real user's
session. A live-session capture is still outstanding.

## Assertions

The harness fails rather than producing evidence when:

- `--av-surface` / `--av-primary` do not match the theme
  (light `#FAFAF8` / `#08070C`, dark `#08070C` / `#C9FA00`);
- `data-theme` does not match the requested appearance;
- a workspace with `#B3123C` changes `--av-primary` (isolation);
- the workspace accent is not applied to `--av-workspace-accent` when the
  workspace *has* customised;
- workspace branding survives sign-out.

Current result: **PASS** on all 22 captures.
