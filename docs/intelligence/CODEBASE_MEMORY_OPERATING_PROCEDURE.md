# Avenize Codebase Memory Operating Procedure

## Before implementation
1. Read DESIGN.md and the relevant feature contract.
2. Query local codebase memory/indexing if available.
3. Identify source files, symbols, routes, data dependencies and tests.
4. Compare memory findings with source before making decisions.
5. Record uncertainty when the index is stale or incomplete.

## During implementation
- Keep source-of-truth in Git.
- Keep indexes disposable and rebuildable.
- Do not index secrets, credentials, customer records or production dumps.
- Prefer symbol/dependency queries over copying large files into agent context.
- Keep edits small and reversible.

## After implementation
1. Refresh/re-index changed areas when a local index is used.
2. Check impacted references.
3. Run focused checks.
4. Escalate to broader gates according to the task.
5. Record material findings in the handoff/evidence ledger.

## Failure conditions
Stop and investigate when:
- source and memory disagree materially;
- an index exposes data outside the approved scope;
- the proposed change has an unclear dependency blast radius;
- verification evidence cannot support the requested closure.

## Cost rule
Avenize does not need a paid hosted code-memory service to follow this procedure. A local/free implementation is sufficient for the pre-ads development workflow.
