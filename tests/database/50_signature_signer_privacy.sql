-- Regression: a public signing token may expose the current signer's email,
-- but it must not disclose the email addresses of other signers.

BEGIN;

INSERT INTO public.organizations (id, name)
VALUES ('e5000000-0000-4000-8000-000000000001', 'Signature Privacy Org')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id)
VALUES ('e5000000-0000-4000-8000-000000000002', 'Signature Privacy Business', 'e5000000-0000-4000-8000-000000000001')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.signature_requests (
  id, business_id, title, document_name, document_url, status, expires_at
) VALUES (
  'e5000000-0000-4000-8000-000000000003',
  'e5000000-0000-4000-8000-000000000002',
  'Privacy test agreement',
  'privacy-test.pdf',
  'https://example.invalid/privacy-test.pdf',
  'pending',
  now() + interval '1 day'
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.signature_signers (
  id, request_id, business_id, signer_type, name, email,
  order_index, status, signing_token
) VALUES
  ('e5000000-0000-4000-8000-000000000004',
   'e5000000-0000-4000-8000-000000000003',
   'e5000000-0000-4000-8000-000000000002',
   'external_email', 'Current Signer', 'current.signer@probe.test',
   1, 'pending', repeat('a', 64)),
  ('e5000000-0000-4000-8000-000000000005',
   'e5000000-0000-4000-8000-000000000003',
   'e5000000-0000-4000-8000-000000000002',
   'external_email', 'Other Signer', 'other.signer@private.test',
   2, 'pending', repeat('b', 64))
ON CONFLICT (id) DO NOTHING;

DO $privacy$
DECLARE
  v_result jsonb;
  v_current_email text;
BEGIN
  v_result := public.get_signature_request_by_token(repeat('a', 64));
  v_current_email := v_result #>> '{signer,email}';

  IF v_current_email IS DISTINCT FROM 'current.signer@probe.test' THEN
    RAISE EXCEPTION 'TEST FAIL: current signer email is missing';
  END IF;

  IF v_result::text LIKE '%other.signer@private.test%' THEN
    RAISE EXCEPTION 'TEST FAIL: bearer token exposed another signer email';
  END IF;

  IF (v_result #> '{all_signers,0}') ? 'email'
     OR (v_result #> '{all_signers,1}') ? 'email' THEN
    RAISE EXCEPTION 'TEST FAIL: all_signers contains an email field';
  END IF;
END
$privacy$;

ROLLBACK;
