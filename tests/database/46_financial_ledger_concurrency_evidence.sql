-- AVZ-26 Achievement 3: concurrency + lock-leak evidence on the target server.
-- Run after the ledger suite (which performs the 8 concurrent postings).
-- Confirms: unique journal numbers, no duplicate numbers, no leaked locks.

\set ON_ERROR_STOP on
SET search_path = public;

\echo '--- 1. concurrent postings: unique, non-empty journal numbers ---'
-- Read the durable record the ledger suite wrote. The suite tears its fixtures
-- down, so counting rows here would always report 0 and prove nothing.
select max(value) filter (where metric = 'concurrent_postings')     as concurrent_postings,
       max(value) filter (where metric = 'distinct_entry_numbers')  as distinct_entry_numbers,
       (max(value) filter (where metric = 'concurrent_postings'))
         = (max(value) filter (where metric = 'distinct_entry_numbers')) as numbers_are_unique,
       (max(value) filter (where metric = 'concurrent_postings')) >= 8    as at_least_eight
from tests.ledger_evidence;

\echo '--- 2. no duplicate entry_number anywhere in any tenant ---'
select count(*) as tenants_with_duplicate_numbers
from (
  select business_id, entry_number
  from public.journal_entries
  group by business_id, entry_number
  having count(*) > 1
) d;

\echo '--- 3. leaked transaction locks (must be zero) ---'
-- A lock held by an idle-in-transaction session, or any lock still held on
-- journal tables after the postings completed, is a leak. Count only locks
-- belonging to sessions that are NOT the current one and NOT idle-committed.
select count(*) as leaked_locks
from pg_locks l
join pg_stat_activity a on a.pid = l.pid
where a.pid <> pg_backend_pid()
  and l.granted
  and l.relation is not null
  and l.relation::regclass::text in (
    'public.journal_entries', 'public.journal_lines',
    'public.accounts', 'public.invoices');

\echo '--- 4. no session is left idle-in-transaction ---'
select count(*) as idle_in_transaction
from pg_stat_activity
where state = 'idle in transaction'
  and pid <> pg_backend_pid();

\echo '--- 5. every journal entry is balanced (debits = credits) ---'
select count(*) as unbalanced_entries
from public.journal_entries je
where exists (
  select 1 from public.journal_lines jl
  where jl.journal_entry_id = je.id
  group by jl.journal_entry_id
  having round(sum(jl.debit),2) <> round(sum(jl.credit),2)
);

\echo '--- 6. staff attribution: no posted_by outside staff(id) ---'
select count(*) as orphan_posted_by
from public.journal_entries je
where je.posted_by is not null
  and not exists (select 1 from public.staff s where s.id = je.posted_by);
