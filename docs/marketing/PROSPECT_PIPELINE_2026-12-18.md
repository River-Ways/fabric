# Prospect pipeline — first 20 businesses

**Owner:** marketing lead. **Review:** weekly, Friday. **Target:** 20 scored
prospects by 22 December 2026, first 10 contacted by 24 December.

## The rule that governs everything here

No paid traffic until public intake is live. Until the production migration is
approved, every campaign must use a **verified contact route**: a monitored
mailbox or a direct message channel, never the enquiry form. A campaign that
sends people to a form that loses submissions is worse than no campaign.

## Ideal customer profile

| Attribute | Target | Why it matters |
|---|---|---|
| Headcount | 10–100 (sweet spot 15–50) | Large enough to feel coordination pain, small enough to decide quickly |
| Location | Nigeria — Lagos, Abuja, Port Harcourt first | Naira pricing, local payment rails, reachable in person |
| Money flow | Issues quotes or invoices; carries receivables | The product's sharpest wedge is quote → invoice → payment follow-up |
| Field work | Delivery, installation, inspection or site teams | Attendance, tasks and projects become immediately useful |
| Buying style | Owner or MD decides | Avoids procurement cycles that outlast a January launch |
| Current tools | WhatsApp groups + Excel/paper | Observable signal that a connected system is missing |

### Strong-fit sectors

1. **Distribution and wholesale** — price lists in PDF, orders on WhatsApp, receivables chased by phone.
2. **Professional services** (accounting, consulting, architecture, engineering) — quotes, project delivery, billable time.
3. **Education** (private schools and groups) — staff attendance, fees invoicing, parent communication.
4. **Diagnostics and clinics** — appointments, patient follow-up, supplier orders.
5. **Facilities and property management** — tenants, work orders, inspections, invoicing.
6. **Logistics and haulage** — dispatch, proof of delivery, fuel and cost tracking.

### Disqualify early

- Fewer than 5 staff, or a solo trader (no coordination pain to solve).
- Already running a full ERP with a mandated vendor.
- Franchise or branch with systems dictated by a head office you cannot reach.
- No reachable decision maker after two attempts.
- Direct competitor or reseller of a competing suite.

## Scoring (use it, do not eyeball it)

Score each criterion 0–2. A prospect needs **8 or more** to enter outreach.

| Criterion | 0 | 1 | 2 |
|---|---|---|---|
| Pain visibility | No public signal | Some manual-process signals | Clear signal (PDF price list, "DM to order", spreadsheet screenshots) |
| Ability to pay | Unknown | Small but operating | Established, multiple staff, physical presence |
| Reachability | Generic inbox only | Contact form or social DM | Named owner or MD, direct route |
| Data readiness | Paper only | Excel | Excel plus a system they already dislike |
| Timing | No signal | "Growing", hiring | Opening a branch, hiring ops staff, recently funded |

## Sourcing recipe (60 minutes for 20 prospects)

1. **Google Maps** — search `building materials market Lagos`, `private schools Lekki`, `dental clinic Abuja`, `logistics company Port Harcourt`. Record businesses with 20+ reviews and a website.
2. **LinkedIn company search** — filter by industry and company size 11–50, location Nigeria. Record the website and whether the page names a founder.
3. **Association member lists** — manufacturers' associations, school proprietors' associations, facility management groups. These publish member directories with websites.
4. **Instagram business accounts** — "DM to order" in the bio is the strongest single signal of the problem we solve.
5. **Referral asks** — one message to five existing contacts: "Who do you know running a 20–50 person distribution or services business in Lagos?"

Record every prospect in the worksheet below **and** in Avenize's own pipeline
(dogfooding: it is the same journey we are selling).

## The pipeline is a file, not a table in a document

`marketing/prospects.csv` is the source of truth. It is validated, so it cannot
quietly become a list of names:

```bash
python3 scripts/marketing/pipeline.py            # weekly report
python3 scripts/marketing/pipeline.py --check    # validate only (CI-able)
```

Every row must carry: business name, sector, city, website, **evidence of a real
operational problem**, contact route, source, five scores (0–2), the stage, the
next action and its due date, and an owner.

The validator rejects a row when:

- evidence is shorter than 20 characters (no "good fit" placeholders),
- sector, contact route or source is missing,
- a score is not 0–2, or `score_total` does not equal the sum of the criteria,
- the stage is not one of New → Contacted → Conversation → Qualified → Demo →
  Trial → Paying → Lost,
- **a prospect is past `New` with a score below 8** — the gate is enforced, not
  advisory,
- a due date is not `YYYY-MM-DD`.

Columns:

| Column | Filled by | Notes |
|---|---|---|
| `business_name`, `sector`, `city`, `website` | research | Website may be empty only if the business has no site |
| `evidence` | research | The observable problem, in one sentence, from their site or socials |
| `contact_route`, `source` | research | Route = how we reach them; source = where we found them |
| `score_pain` … `score_timing` | research | 0–2 each, per the rubric above |
| `score_total` | computed | Must equal the sum |
| `stage`, `next_action`, `next_action_due`, `owner` | marketing | Updated the day anything changes |
| `notes` | marketing | Quote the pain verbatim after a call |

The weekly report prints prospects / scored 8+ / contacted / overdue next steps,
a stage breakdown, the overdue items by name, and the gap to the definition of
done. Run it every Friday; it is the agenda.

## Why the table is not pre-filled

The research tool available in this environment hit its usage limit on
2026-12-18, so `marketing/prospects.csv` contains a header and nothing else.
Inventing twenty plausible businesses would produce a list that cannot be
contacted and would waste the first week of outreach. The recipe above is
designed to be executed by a person with a browser in one sitting; it can also
be run by an agent once search access is restored. The validator and the weekly
report are already in place, so filling the file is the only remaining work.

## Definition of done for this deliverable

- 20 rows filled, each with a website and an observed signal.
- At least 12 scored 8 or above.
- At least 10 with a named decision maker or a direct route.
- Every prospect exists in the Avenize pipeline with the same stage.
