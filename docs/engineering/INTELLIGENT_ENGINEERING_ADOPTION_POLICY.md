# Intelligent Engineering Adoption Policy

Status: ACTIVE · Owner: repository maintainer · Applies to every AI developer and human contributor
Authority: subordinate to `docs/constitution/AVENIZE_PRODUCT_CONSTITUTION.md` and `docs/constitution/AVENIZE_EXCELLENCE_CONSTITUTION.md`

## 1. The rule

External repositories, engineering handbooks, security standards and reference architectures are
**learning material, not deliverables**.

We do not clone, vendor, wholesale-import or reproduce them. We study the source, understand the
principle, adapt it to Avenize, implement it natively, and verify it independently.

> Learn from the textbook. Do not photocopy the textbook into the codebase.

A practice is adopted because it solves a demonstrated Avenize problem — never because a well-known
company uses it.

## 2. The five-question relevance test

Every proposed practice must answer all five before any code is written:

1. **What problem does it solve?** Name the failure mode in concrete terms.
2. **Does that problem exist in Avenize?** Cite the file, table, migration, incident or measurement.
3. **What is the simplest correct implementation?** Prefer the smallest change that closes the gap.
4. **Can compliance be automated or tested?** If it cannot be verified, it is documentation, not a control.
5. **Will it delay the January 2027 customer launch unnecessarily?**

If any answer is "no meaningful application", record the exclusion and its reason. An excluded
practice with a written reason is a successful outcome, not an omission.

## 3. The adoption sequence

| Step | Output |
|---|---|
| Study | The source, its intent, its documented failure modes |
| Understand | The principle, stated in one paragraph without jargon |
| Adapt | The Avenize-specific shape: GitHub, Cloudflare Workers, Supabase/Postgres, multi-tenant SaaS, AI contributors |
| Implement | Native code, reusing existing Avenize components first |
| Verify | Automated test or gate, with evidence recorded |
| Record | Source, adaptation rationale, evidence, remaining limitation |

## 4. What we study and what we actually implement

| Studied | Avenize implements | Never imported |
|---|---|---|
| OWASP ASVS | Avenize auth, authorization, tenant-isolation and abuse-control tests against our own RLS and RPCs | Their checklist text, scanners as a dependency |
| Google code review practice | Our PR + independent-review rules for high-risk and cross-domain work | Their tooling |
| NIST SSDF | Our security lifecycle, vulnerability handling and evidence discipline | Their document set |
| SLSA | Verifiable build provenance for the Cloudflare artifact | Their build system |
| Google SRE | Our monitoring, incident response, rollback and reliability targets | Their platform |
| WCAG | Accessible Avenize workflows, enforced by our own UX gate | A component library |
| obra/superpowers | Avenize AI-developer execution discipline (already scoped by issue #974 and PR #967) | The skill tree as a runtime dependency |

## 5. Prohibitions

- No wholesale repository import, vendoring, fork or subtree merge.
- No new runtime dependency, framework, service or abstraction where the capability already exists.
- No recreation of functionality that already works.
- No documentation volume as a substitute for a working control.
- No weakening of a gate, test or security control to make a check green.
- No adoption work that displaces a Track A launch blocker or a Track B marketing task.

## 6. Time discipline

Initial adoption of external engineering standards is capped at **3–4 working days total**, not per
item. Anything that cannot be finished inside that cap is either deferred to Track C or recorded as
excluded. Engineering maturity work does not hold up marketing or the January launch unless it
uncovers a genuine launch blocker.

## 7. Measurement

Success is not measured by how much external material was imported. It is measured by capability
gained: a failure mode that can no longer occur, a control that now runs automatically, a customer
journey that is now verifiable.

The integration target is Avenize's own coherent engineering system — stronger than any single
reference because the strongest ideas are combined into one architecture, expressed in our own code.
