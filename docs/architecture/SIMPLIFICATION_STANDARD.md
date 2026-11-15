# Behaviour-preserving simplification standard

Simplification is an ongoing engineering practice, not a one-off cleanup.

## Default rule

Prefer the smallest implementation that preserves the observable behaviour and the guarantees the product actually needs. Do not add a new abstraction, registry, configuration list, wrapper, fallback, or state unless it has a named consumer and a testable responsibility.

## Required workflow

For every feature, bug fix, refactor, and release change:

1. **Establish current truth.** Inspect the current branch, callers, data contracts, runtime configuration, tests, and production constraints. Do not rely on stale comments or old architecture documents when code or live evidence contradicts them.
2. **Find the authoritative owner.** Reuse an existing source of truth rather than creating a second list, registry, helper, cache, or policy.
3. **Prove redundancy before removal.** Search all consumers, dynamic references, build scripts, workflows, tests, migrations, and runtime entry points. An absence from a narrow text search is not proof of non-use.
4. **Choose the smallest change.** Prefer deleting duplicate logic or clarifying an existing contract over introducing a framework or broad rewrite.
5. **Preserve observable behaviour.** Keep route precedence, error handling, security boundaries, tenant isolation, data semantics, accessibility, performance requirements, and compatibility unless a separately approved change explicitly alters them.
6. **Test the contract.** Add or update focused regression tests. Run the narrowest relevant tests first, then typecheck, lint, full unit tests, build, and security/route checks as appropriate.
7. **Report evidence.** Record the exact base and resulting commit, changed files, removed complexity, tests actually executed and their results, unresolved risks, and any action deliberately not taken.

## Non-negotiable safeguards

- Never remove or weaken authentication, authorization, RLS, tenant scoping, auditability, payment verification, input validation, rate limiting, security headers, migration ordering, or fail-closed deployment controls merely to reduce code.
- Never collapse distinct data contracts because their names or consumers appear similar. Verify schema, ownership, lifecycle, and read/write semantics first.
- Never edit historical migrations to make the current code appear simpler. Use forward-only, reviewed migrations when schema changes are genuinely necessary.
- Never claim tests passed unless they were executed and their output was observed.
- Never merge, deploy, alter production data, or change billing without the required explicit authorization.

## Review questions

- Is this code used? By which direct, indirect, generated, or external consumers?
- Does another implementation already own this behaviour?
- Can the same behaviour be expressed with fewer branches, lists, files, or dependencies?
- Does the abstraction reduce total complexity, or merely move it elsewhere?
- What exact behaviour would change if this were removed?
- Which regression test proves the behaviour that must remain?

## Definition of done

A simplification is complete only when its behaviour is covered, its callers are reconciled, relevant checks have run, and the resulting change is independently reviewable. Smaller line count alone is not success; fewer independent decisions and fewer failure modes are.
