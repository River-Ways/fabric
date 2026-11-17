# Upstream references and provenance

This first-party skill pack is independently authored for Avenize. It does not vendor upstream skill files or execute upstream code.

| Source | Reference | Intake evidence | Use in Avenize |
|---|---|---|---|
| [Ponytail](https://github.com/DietrichGebert/ponytail) | MIT | Upstream `skills/ponytail/SKILL.md` was read; fetched blob SHA `d64edd32265ba21cbf5270158f04e97d96925f27`. | Inspiration for minimal complete changes, caller tracing and explicit skipped-check reporting. |
| [Matt Pocock skills](https://github.com/mattpocock/skills) | MIT | Upstream README fetched; blob SHA `f7038f139299985eea6c3e18398dbafb379a0010`. | Inspiration for composable engineering practices, TDD, concise shared vocabulary and feedback loops. |
| [Emil Kowalski skills](https://github.com/emilkowalski/skills) | MIT | Upstream README fetched; blob SHA `97b93db915c578349e8df2b6d6d4353d558fac5f`. | Inspiration for purposeful motion, interaction quality, performance and design review. |

**Important provenance limit:** the hashes above are Git blob hashes for the specific files inspected, not upstream commit SHAs. They are not immutable repository-version pins. No upstream files have been copied. Before any future vendoring or direct installation, resolve and record the exact upstream commit SHA, re-check its license and inspect every selected file and executable hook at that commit.

No third-party skill installer, lifecycle hook, shell command, MCP server or plugin is enabled by this change.
