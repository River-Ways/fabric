# Private electronic-signature document access

Avenize keeps signing documents in the private `documents` Storage bucket.
The browser must never treat `getPublicUrl()` as authorization for a private
object.

## Flow

- Business users upload PDF, PNG, JPEG or WebP documents to a business-scoped
  object path: `<business_id>/signatures/<random-id>-<filename>`.
- The signature request stores that object path, not a public URL.
- Business users open or download documents through a short-lived signed URL
  created after checking the business-scoped path.
- External signers use the `signature-public` Edge Function. It validates a
  256-bit signing token, request/signer status and expiry, applies an IP-based
  database rate limit, and returns a signed URL with a 30-minute maximum lifetime (never beyond request expiry).
- Public signing RPCs are no longer executable by `anon` or
  `authenticated`; the Edge Function uses the service role after validating
  the bearer token.
- Signature images are limited to PNG, JPEG or WebP data URLs up to 256 KB.
  The database RPC independently validates the format and 350 KB encoded
  payload limit before storing the signature evidence.

## Release conditions

The Edge Function has been added to the repository with `verify_jwt = false`
because the 256-bit signing token is its authentication credential. It is not
deployed to production yet. Before release, deploy the function and run public
signing tests covering valid, expired, replayed, declined and cross-business
tokens, plus private document access and rate limiting.
