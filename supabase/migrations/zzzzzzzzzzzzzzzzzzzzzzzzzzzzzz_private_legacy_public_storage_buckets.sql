-- Keep public object access limited to explicitly public product assets.
-- These two legacy buckets were empty at the live inventory check and have no
-- identified application upload/read references. Preserve the bucket records,
-- but do not expose future objects through public URLs.

UPDATE storage.buckets
SET public = false
WHERE id IN ('Avatar', 'announcements')
  AND public IS DISTINCT FROM false;

DO $assert$
BEGIN
  IF EXISTS (
    SELECT 1 FROM storage.buckets
    WHERE id IN ('Avatar', 'announcements')
      AND public IS DISTINCT FROM false
  ) THEN
    RAISE EXCEPTION 'Legacy Avatar/announcements buckets remain public';
  END IF;

  IF EXISTS (
    SELECT 1 FROM storage.buckets
    WHERE public = true
      AND id NOT IN ('avatars', 'brand-assets')
  ) THEN
    RAISE EXCEPTION 'An unapproved public storage bucket remains';
  END IF;
END
$assert$;
