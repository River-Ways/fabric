---
name: openclaude-skill
description: Avenize coding-agent operating skill for OpenClaude-compatible agents. Enforces inspect → plan → implement → test → verify → commit discipline without adding paid dependencies.
---
# Avenize OpenClaude Skill
Use OpenClaude as an implementation agent around the existing Avenize repository. This skill does not add OpenClaude to the Avenize runtime.
## Rules
1. Read DESIGN.md and relevant Avenize skill files before UI work.
2. Inspect existing code and patterns before creating new abstractions.
3. Never add a paid dependency when existing code, browser APIs, or open-source tooling can solve the problem.
4. Preserve business behavior unless explicitly changed.
5. Prefer small, reversible changes.
6. Run focused checks first, then applicable production gates.
7. For UI, verify desktop/mobile/accessibility.
8. For security changes, run applicable security gates.
9. Report files changed, checks, failures, and remaining risks.
10. Never claim runtime/deployment verification without evidence.
## Protocol
Inspect → Plan → Implement → Verify → Close.
Before closing, commit to a feature branch and open a PR rather than silently changing production.
