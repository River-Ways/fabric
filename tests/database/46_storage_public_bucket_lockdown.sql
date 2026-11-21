-- Run after the storage public-bucket lockdown migration.
BEGIN;

DO $test$
BEGIN
  IF EXISTS (
    SELECT 1 FROM storage.buckets
    WHERE id IN ('Avatar', 'announcements')
      AND public IS DISTINCT FROM false
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: legacy Avatar/announcements bucket is public';
  END IF;

  IF EXISTS (
    SELECT 1 FROM storage.buckets
    WHERE public = true
      AND id NOT IN ('avatars', 'brand-assets')
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: public bucket is outside the approved asset allowlist';
  END IF;

  IF EXISTS (
    SELECT 1 FROM storage.buckets
    WHERE id IN ('avatars', 'brand-assets')
      AND public IS DISTINCT FROM true
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: intentionally public product assets were changed';
  END IF;
END
$test$;

ROLLBACK;
