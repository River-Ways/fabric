-- ============================================================================
-- Attribution: capture the full campaign-touch vocabulary (ads readiness).
--
-- WHY: the attribution chain preserved utm_source/medium/campaign, landing path
-- and referrer, but dropped utm_term, utm_content and every ad-platform click id
-- (gclid/fbclid/ttclid/msclkid). Paid campaigns routinely identify the creative
-- and keyword through those fields, so without them a paid landing could not be
-- attributed to the ad that produced it.
--
-- Additive only: nullable columns, no backfill, no policy, no grant change. The
-- uniqueness of a first-touch/last-touch pair is unaffected (touch_type already
-- distinguishes them), so this migration is a schema extension, not a rule change.
-- ============================================================================

alter table public.discovery_referrals
  add column if not exists term text,
  add column if not exists content text,
  add column if not exists gclid text,
  add column if not exists fbclid text,
  add column if not exists ttclid text,
  add column if not exists msclkid text;
