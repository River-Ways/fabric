# Email authentication — current state and rollout order

**Status:** planning. No record changes proposed for today.

## What is true today (measured 2026-12-18)

| Record | Value | Meaning |
|---|---|---|
| MX | `eforward1–5.registrar-servers.com` | Namecheap email forwarding, not a mailbox host |
| SPF | `v=spf1 include:spf.efwd.registrar-servers.com ~all` | Only the forwarder is authorised to send |
| DMARC | **absent** | No policy; a receiver has no instruction for a failing message |
| DKIM | **no selector found** on the common names | Nothing signs outbound mail for this domain |

Two consequences, and they point in opposite directions:

1. **Forwarding will probably deliver.** With no DMARC policy, a forwarded
   message is not rejected for losing alignment. "Probably" is the correct word:
   only a delivered message proves it, which is why the inbox test is a gate.
2. **Anyone can send as `@avenize.com`.** Without DMARC, a receiver has no
   instruction to reject a spoofed message. For a product that will take
   payments, that is a live phishing exposure, not a theoretical one.

## Why not simply add `p=reject` now

Because the business currently relies on forwarding. Forwarding breaks SPF
alignment by design (the forwarder becomes the sender), and a strict DMARC
policy with no DKIM from the forwarder causes exactly the messages we want —
enquiries — to be rejected or quarantined. Tightening enforcement before the
forwarding path is tested would break the customer route we are about to
publish.

## Rollout order

Each step has an acceptance criterion that cannot be met by editing a DNS zone.

### 1. Confirm the forwarding rule
Namecheap → Domain List → avenize.com → Advanced DNS / Email Forwarding.
Acceptance: a rule exists for `sales@` pointing at a monitored mailbox.

### 2. Test external delivery and replies
Send from a non-Avenize account; confirm arrival, reply, spam placement,
attachments and mobile. Acceptance: the checklist in
`docs/marketing/SALES_INBOX_STANDARD.md` is complete.

### 3. Establish legitimate senders
Inventory every service that sends mail as Avenize — Supabase auth emails,
Resend (transactional), any provider used for campaigns — and record the
SPF/DKIM each one requires. Acceptance: a written list, one row per sender, with
the DNS records it needs.

### 4. Publish DMARC in monitoring mode
```
_dmarc.avenize.com.  TXT  "v=DMARC1; p=none; rua=mailto:dmarc@avenize.com; fo=1"
```
`p=none` changes nothing about delivery; it asks receivers to send reports.
Acceptance: reports arriving at the reporting address for at least two weeks.

### 5. Review before enforcing
Read the reports. Confirm that every legitimate sender passes and that forwarded
enquiries still arrive. Only then consider `p=quarantine`, and only with a
percentage rollout (`pct=25`) before full enforcement.

Acceptance for enforcement: a fortnight of reports with no legitimate source
failing, plus one delivered enquiry through the forwarded address.

## What this roadmap deliberately does not do

- It does not add DKIM for a forwarder that does not sign. If Namecheap
  forwarding cannot sign, the correct fix is a real mailbox host, not a DNS
  workaround.
- It does not enable enforcement to look thorough. A policy that breaks
  enquiries is worse than no policy.
- It does not assume the reports will be readable by a person; `rua` addresses
  receive XML that needs a reader, and that tooling decision is part of step 5.

## Related

- `docs/marketing/SALES_INBOX_STANDARD.md` — the inbox this protects
- `docs/operations/PRODUCTION_APPLY_REVIEW_2026-12-18.md` — the intake that will
  eventually replace the email fallback
