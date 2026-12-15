-- Read-only certification for one real provider-confirmed and settled payment.
-- Inputs passed using psql -v provider=... -v reference=... -v currency=...
-- -v plan=... -v billing=... (the application never concatenates SQL).
-- A row of eleven 't' values means payment, accounting and entitlement agree.
--
-- This file is NOT a self-contained suite and cannot pass on a fresh database:
-- it certifies that ONE specific real settled payment reconciled across the
-- payment, accounting and entitlement tables. With no -v inputs psql leaves the
-- :'provider' placeholders unexpanded and the whole file dies with a bare
-- "syntax error at or near ":"" that reads like a broken test. Fail loudly and
-- explain the requirement instead.
\if :{?reference}
\else
\echo 'SKIP 44_ads_payment_reference_proof: production certification instrument.'
\echo 'It requires one real settled payment, not a fresh database.'
\echo 'Supply the evidence with:'
\echo '  psql "$DB_URL" -v provider=paddle -v reference=REF -v currency=NGN'
\echo '       -v plan=PLAN -v billing=monthly'
\echo '       -f tests/database/44_ads_payment_reference_proof.sql'
\quit
\endif
select
  (tx.status = 'success') as settled,
  (tx.currency = :'currency') as currency_matches,
  (tx.plan_code = :'plan') as plan_matches,
  (tx.billing_cycle = :'billing') as cycle_matches,
  (tx.amount_cents is not null and tx.amount_cents > 0) as amount_positive,
  (bs.status = 'active' and bs.business_id=tx.business_id and
    bs.provider=tx.provider and bs.last_payment_reference=tx.provider_reference) as active_sub,
  (select count(*) = 1 from public.subscription_payments sp
    where sp.business_id=tx.business_id
      and sp.provider=tx.provider and sp.provider_payment_id=tx.provider_reference
      and sp.amount_cents=tx.amount_cents and sp.currency=tx.currency
      and sp.status='successful') as one_receipt,
  (select count(*)=1 from public.payments p
    where p.business_id=tx.business_id and p.provider=tx.provider
      and p.provider_reference=tx.provider_reference
      and p.currency=tx.currency and p.amount=tx.amount_cents::numeric/100
      and p.type='income' and p.payment_type='receive'
      and p.status='completed') as one_accounting_row,
  (tx.metadata#>>'{attribution,source}' = 'production-proof') as attribution_source,
  (tx.metadata#>>'{attribution,medium}' = 'e2e') as attribution_medium,
  ((tx.provider <> 'paddle' or tx.metadata->>'environment' = 'production') and
    (tx.metadata->>'source' = 'avenize_subscription_checkout' or
     tx.metadata->>'kind' = 'subscription_checkout')) as authorized_checkout_origin
from public.payment_transactions tx
join public.business_subscriptions bs on bs.business_id=tx.business_id
where tx.provider=:'provider'
  and (tx.provider_reference=:'reference' or
       tx.metadata->>'internal_reference'=:'reference')
  and tx.kind='subscription_checkout'
limit 2;
