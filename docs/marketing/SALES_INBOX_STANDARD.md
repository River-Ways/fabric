# Sales inbox — operating standard and go-live checklist

**Status:** not live. `sales@avenize.com` is approved as the public address; the
forwarding rule and the reply test are not done, so the address must not be
published yet.

## What this inbox is for

Inbound enquiries from the website, campaigns and direct messages. Not for
security reports (`security@`), privacy requests (`privacy@`), legal notices
(`legal@`) or product support (`support@`). Those already have owners and
different response standards; mixing them is how a sales enquiry gets answered
last.

## Ownership

| Role | Who | Responsibility |
|---|---|---|
| Accountable | repository owner | Owns the address, decides the destination |
| Primary responder | to be named | Replies within one business day |
| Backup responder | to be named | Covers absence; must be able to reply, not only read |

**Two people must have access before the address is published.** A public
address with a single holder fails the first time that person is ill or
travelling, and the prospect experiences exactly the silence we are trying to
fix.

**Both accounts must have two-factor authentication.** A published address
attracts phishing; the mailbox becomes a route into the business.

## Destination decision

Forwarding is the cheapest option and is sufficient for the first twenty
conversations. It has one real limitation: replies come from the destination
mailbox, so the From line will not read `sales@avenize.com` unless a real
mailbox host is used with send-as.

| Option | Cost | Reply appears from | Suitable for |
|---|---|---|---|
| Forward to a dedicated Gmail | free | the Gmail address | first conversations |
| Forward to an existing business inbox with a label | free | that inbox | first conversations, less separation |
| Real mailbox (Zoho, Google Workspace) | ~₦1–6k per user / month | `sales@avenize.com` | once volume or brand trust matters |

Do not publish the address on the strength of DNS records. Only a delivered
message and a delivered reply prove it works.

## Go-live checklist

- [ ] Destination mailbox exists and is controlled by the owner
- [ ] A second person has access and can reply
- [ ] Two-factor authentication on every account with access
- [ ] Namecheap forwarding rule `sales@avenize.com` → destination saved
- [ ] External message sent from a non-Avenize account arrives within 60s
- [ ] Message does not land in spam
- [ ] Reply from the destination reaches the original sender
- [ ] Reply is legible: the From line is understandable to a stranger
- [ ] Attachment and link survive forwarding
- [ ] Mobile client tested
- [ ] `VITE_SALES_EMAIL=sales@avenize.com` set in the build environment
- [ ] Website shows the address; form fallback renders on a forced failure
- [ ] Address published (site footer, campaigns, signatures)

Rollback is one step: unset `VITE_SALES_EMAIL`. The website stops showing the
address immediately; nothing else changes.

## Response standard

- Acknowledge every enquiry **within one business day**, even when the full
  answer takes longer. Silence is the failure mode being fixed.
- Reply from a person, with a name. No "Dear valued customer".
- Ask one question that moves the conversation forward; do not attach a deck.
- Record the enquiry in the pipeline the same day, with `source` set.

### Acknowledgement template

> Subject: Re: your enquiry
>
> Hi {name},
>
> Thank you — I have your message and I am the person who will answer it.
>
> One question so my reply is useful: {the single most important question for
> their sector}.
>
> I will come back to you by {date}.
>
> {name}, Avenize

## Handling

- **Phishing or spoofed mail**: do not reply, do not click. Report it, and note
  the sender in the security log. The domain currently has no DMARC policy, so
  spoofing is possible (see `docs/security/EMAIL_AUTHENTICATION_ROADMAP.md`).
- **Privacy request** arriving at sales@: forward to `privacy@` and tell the
  sender it has been routed.
- **Security report** arriving at sales@: forward to `security@` immediately;
  do not attempt to triage it.
- **Spam**: mark and delete; do not reply to opt out of a list you never joined.

## Metrics for this inbox

- enquiries received
- median time to first reply (target: under one business day)
- enquiries that became a conversation
- enquiries that became a qualified prospect

An inbox with fast replies and no conversations means the message is wrong, not
the channel.
