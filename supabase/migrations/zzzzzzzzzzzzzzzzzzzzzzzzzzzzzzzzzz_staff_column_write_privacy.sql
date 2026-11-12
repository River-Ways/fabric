-- The row-level self-update policy is not a column boundary. A row owner
-- must not be able to change role, business membership, lifecycle or identity
-- authority fields through the same endpoint used by Profile.tsx.

REVOKE INSERT, UPDATE, DELETE ON TABLE public.staff FROM PUBLIC, anon, authenticated;

-- Preserve the profile fields actually written by Profile.tsx. RLS still
-- restricts self-service updates to the caller's own staff row.
GRANT UPDATE (
  full_name,
  phone,
  job_title,
  department,
  date_of_birth,
  pronouns,
  bio,
  hobbies,
  location,
  emergency_contact,
  avatar_url
) ON TABLE public.staff TO authenticated;

