# Live-catalog function recovery evidence

These files preserve two anonymous-executable public function definitions that were present in the live Supabase catalogue but had no runnable source file in the repository during the 2026-12-27 audit.

**The `*.sql.txt` file in this directory is a live-catalog snapshot only. It is evidence, not a migration, and must not be replayed directly.**

The exact applied migration payload for these two functions was subsequently recovered read-only from `supabase_migrations.schema_migrations`:
- Ledger version: `20260915234628`
- Ledger name: `20260916000400_public_regional_pricing_contract`
- Archived evidence: `docs/security/migration-ledger-archive/20260915234628_20260916000400_public_regional_pricing_contract.sql.txt`

The archive file preserves the exact ledger payload and remains non-runnable. It does not repair the clean-install chain. The functions still need to be restored through a properly generated, reviewed migration using the Supabase CLI, with dependency, behavior and ACL parity verified in a disposable clean database before any production change.

Read-only live catalogue facts:
- `public.get_public_country_options()`: SECURITY DEFINER; result `jsonb`; `search_path = public, extensions, pg_temp`; EXECUTE granted to `anon` and `authenticated`.
- `public.get_public_regional_pricing(text,text)`: SECURITY DEFINER; result `jsonb`; `search_path = public, extensions, pg_temp`; EXECUTE granted to `anon` and `authenticated`.

The ledger provenance for these two definitions is now recovered. Their original runnable source-control provenance remains absent.
