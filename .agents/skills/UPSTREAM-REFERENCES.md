# Upstream references and provenance

This first-party skill pack is independently authored for Avenize. It does not vendor upstream skill files or execute upstream code.

The following exact upstream commits and license files were checked during intake:

| Source | Immutable upstream commit | License evidence | Selected reference file | Use in Avenize |
|---|---|---|---|---|
| [Ponytail](https://github.com/DietrichGebert/ponytail) | [`96608e078b2d5ea607c5c3b8b5a54d1c1fba6846`](https://github.com/DietrichGebert/ponytail/commit/96608e078b2d5ea607c5c3b8b5a54d1c1fba6846) | MIT; LICENSE blob `715d483338cea4365f0d91a27799cf61226d6bcf` | `skills/ponytail/SKILL.md`, blob `d64edd32265ba21cbf5270158f04e97d96925f27` | Minimal complete changes, caller tracing and explicit skipped-check reporting. |
| [Matt Pocock skills](https://github.com/mattpocock/skills) | [`5863806dd4e15c63174bee4e7515a4256792ecfa`](https://github.com/mattpocock/skills/commit/5863806dd4e15c63174bee4e7515a4256792ecfa) | MIT; LICENSE blob `f1dd2c09108dde1a5f56097cee8461b3ea834499` | `skills/engineering/tdd/SKILL.md`, blob `01eadaa34e7c9a63a67d6dc3cce1cc81b0e49985` | Test-first workflow and behavioral tests at public interfaces. |
| [Emil Kowalski skills](https://github.com/emilkowalski/skills) | [`64eb3deb9a5fbfa041faf783e0bc3fd635872e9c`](https://github.com/emilkowalski/skills/commit/64eb3deb9a5fbfa041faf783e0bc3fd635872e9c) | MIT; LICENSE blob `57b46f1fd11dc62351ea548104a88aa3f659c11b` | `skills/emil-design-eng/SKILL.md`, blob `5155a4bf33e99028645dbdad4c049a3d209b1f21` | Purposeful motion, interaction quality, performance and design review. |

## Reuse boundary

- These upstream files were read for design/engineering reference only; none was copied into this repository.
- Because no upstream expression is vendored, the Avenize-authored skills do not rely on these licenses for redistribution.
- If future work copies or adapts substantial upstream text or code, preserve the applicable copyright and MIT license notice and re-review the exact copied material.
- Pin any future installer or direct dependency to the exact commit above (or a newly reviewed commit); do not track a floating branch or auto-update silently.
- Review any new scripts, hooks, plugins or dependencies separately. This PR adds no executable hooks, scripts, dependencies, network calls, secrets or auto-install behavior.
