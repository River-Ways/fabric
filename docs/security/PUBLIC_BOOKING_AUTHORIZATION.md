# Public appointment booking authorization

The public-booking RPC `book_appointment_by_slug` is callable by authenticated
users only. It intentionally resolves the business from a public slug so a
customer can book without belonging to the business.

The hardened function now:

- Requires an authenticated Supabase user.
- Applies an atomic server-side limit of five booking attempts per user per
  60-second window through `check_edge_rate_limit`.
- Validates name, email, phone, notes, business slug and a future appointment
  start time before writing.
- Requires the selected service to be active and owned by the slug-resolved
  business.
- Requires an optional staff member to be active and owned by that same
  business, preventing cross-business staff assignment.
- Preserves existing client name and phone details on an email conflict; a
  booking attempt cannot overwrite an existing client record.
- Retains the double-booking overlap check.

Regression test: `tests/database/50_public_booking_authorization.sql`.
The migration and test have passed together in a production-schema transaction
rehearsal that was rolled back. The migration has not been applied to production.
