# Brand evidence — 2026-12-19

Rendered evidence for the identity repair, captured from the built application
(Vite dev server, real Chromium, service worker blocked so the bundle is fresh).

## Method

Each capture sets `localStorage['avenize-appearance']` before first paint, then
asserts the *computed* values rather than trusting the stylesheet:

| Token | Light | Dark |
|---|---|---|
| `--av-surface` | `#FAFAF8` | `#08070C` |
| `--av-primary` | `#08070C` | `#C9FA00` |
| `--av-accent-fill` | `#C9FA00` | `#C9FA00` |
| `--av-text` | `#08070C` | `#F6F5F1` |

`body` background resolves to `rgb(250,250,248)` / `rgb(8,7,12)`, confirming the
tokens reach the rendered document and are not a neutral fallback.

## Files

`desk-*` = 1440×900 desktop. `mob-*` = 390×844 mobile (touch, mobile UA).

- `{desk,mob}-home-{light,dark}.png` — landing
- `{desk,mob}-pricing-{light,dark}.png` — pricing
- `{desk,mob}-signup-{light,dark}.png` — signup entry
- `{desk,mob}-login-{light,dark}.png` — login

## Not yet evidenced

Authenticated surfaces — dashboard, settings, branding settings, owner
onboarding and invited-member welcome — require a live session. This
environment has no Supabase credentials (`VITE_SUPABASE_URL` is a
placeholder), so those screens cannot be reached without a session fixture.
They are **not** claimed as certified. The app-shell tokens they depend on are
covered by `src/lib/__tests__` appearance contract tests and by the shared
`data-theme` resolution verified above.
