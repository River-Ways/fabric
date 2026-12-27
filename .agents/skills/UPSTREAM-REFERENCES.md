# Upstream references and provenance

## Addy Osmani Agent Skills

| Item | Value |
|---|---|
| Upstream project | https://github.com/addyosmani/agent-skills |
| Pinned commit | 702dac3bb2282d8c88c003acb15070e21331cd08 |
| License | MIT; verbatim license in `ADDY-AGENT-SKILLS-LICENSE.txt` |
| Adopted upstream skills | context-engineering; code-review-and-quality; debugging-and-error-recovery; doubt-driven-development; test-driven-development; git-workflow-and-versioning; planning-and-task-breakdown; incremental-implementation |

The eight upstream skill files are copied verbatim from the pinned commit. The Avenize delivery overlay and README are project-authored.

## Earlier Avenize skill research

The following sources were reviewed during the earlier Avenize-native skill initiative. Their files were reference material only; no upstream expression is vendored in the Avenize-native skills.

| Source | Immutable upstream commit | License evidence | Selected reference file | Use in Avenize |
|---|---|---|---|---|
| [Ponytail](https://github.com/DietrichGebert/ponytail) | [`96608e078b2d5ea607c5c3b8b5a54d1c1fba6846`](https://github.com/DietrichGebert/ponytail/commit/96608e078b2d5ea607c5c3b8b5a54d1c1fba6846) | MIT; LICENSE blob `715d483338cea4365f0d91a27799cf61226d6bcf` | `skills/ponytail/SKILL.md`, blob `d64edd32265ba21cbf5270158f04e97d96925f27` | Minimal complete changes, caller tracing and explicit skipped-check reporting. |
| [Matt Pocock skills](https://github.com/mattpocock/skills) | [`5863806dd4e15c63174bee4e7515a4256792ecfa`](https://github.com/mattpocock/skills/commit/5863806dd4e15c63174bee4e7515a4256792ecfa) | MIT; LICENSE blob `f1dd2c09108dde1a5f56097cee8461b3ea834499` | `skills/engineering/tdd/SKILL.md`, blob `01eadaa34e7c9a63a67d6dc3cce1cc81b0e49985` | Test-first workflow and behavioral tests at public interfaces. |
| [Emil Kowalski skills](https://github.com/emilkowalski/skills) | [`64eb3deb9a5fbfa041faf783e0bc3fd635872e9c`](https://github.com/emilkowalski/skills/commit/64eb3deb9a5fbfa041faf783e0bc3fd635872e9c) | MIT; LICENSE blob `57b46f1fd11dc62351ea548104a88aa3f659c11b` | `skills/emil-design-eng/SKILL.md`, blob `5155a4bf33e99028645dbdad4c049a3d209b1f21` | Purposeful motion, interaction quality, performance and design review. |


## Reuse boundary

- Preserve the applicable license and copyright notice whenever upstream text or code is copied or adapted.
- Pin future upstream updates to an immutable commit and re-check license evidence.
- Review any new scripts, hooks, plugins or dependencies separately.
- No upstream installer, floating dependency, auto-update, executable hook or network call is introduced by this adoption.
