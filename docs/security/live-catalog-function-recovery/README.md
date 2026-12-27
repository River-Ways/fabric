# Live-catalog function recovery evidence

These files preserve the current live PostgreSQL definitions of two anonymous-executable public functions that were found in the production catalogue but were absent from both the runnable migration source and the recovered applied-ledger archive during the 2026-12-27 audit.

**These are forensic evidence only. They are not migrations and must not be replayed directly.** The functions need to be re-authored as a new migration using the Supabase CLI, reviewed for dependencies and ACL parity, then verified against a disposable clean database before any production change.

Read-only live catalogue facts:
- `public.get_public_country_options()`: SECURITY DEFINER; result `jsonb`; `search_path = public, extensions, pg_temp`; EXECUTE granted to `anon` and `authenticated`.
- `public.get_public_regional_pricing(text,text)`: SECURITY DEFINER; result `jsonb`; `search_path = public, extensions, pg_temp`; EXECUTE granted to `anon` and `authenticated`.

No migration-ledger payload or source-control provenance was found for these definitions. Do not describe them as recovered applied migrations.
