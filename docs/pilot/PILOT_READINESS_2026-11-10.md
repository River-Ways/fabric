# Avenize Pilot Readiness — First 10 Businesses

**Status:** prepared, not executed. No customer has been contacted, no invitation
sent, no commercial commitment made. This is the preparation kit.

**Companion documents:**
- `DISCOVERY_AND_DEMO_GUIDE_2026-11-10.md` — interview guide, demo script, invitation.

**Grounding:** every product claim below names a surface that exists in the
application today (verified against `src/components/Shell.tsx` navigation and the
canonical pricing seed `20260818200000`). Nothing here describes a planned feature
as if it were shipped. Avenize is **not** certified for production; the pilot
programme is explicitly framed as validation, not launch.

---

## A. Ideal pilot customer profile

Avenize is one connected system (CRM → Projects → Finance → People → Inventory),
not a single-purpose tool. The pilot works best where a business feels the cost of
running these **disconnected** — spreadsheets, WhatsApp threads, and a separate
accounting tool that never quite reconciles.

**Prioritise a business that needs several of these together:**

| Signal | Why it fits Avenize |
|---|---|
| Customer and sales management | CRM, Leads, Quotes, Orders, Requests |
| Project and task coordination | Projects, Tasks, Calendar, Approvals |
| Financial visibility | Finance & Invoices, Payments, Budgets, Cash Flow |
| Staff and payroll management | People, Attendance, Leave, Payroll surfaces |
| Inventory and purchasing | Inventory, Vendors, Purchase Orders |
| Business reporting | Executive Cockpit, Insights, Market Index |

**Good fit signals (aim for 3+):**
- 5–60 people. Below 5 the coordination pain is small; above 60 the buying cycle
  outlasts a pilot.
- Owner or a senior operator is the decision-maker and can see the pain directly.
- Currently running at least two of the above functions in separate tools or
  spreadsheets.
- Willing to give structured feedback weekly for 4–6 weeks.

**Poor fit — do not recruit:**
- A single-person business with no coordination problem.
- A business that only wants one function (they are better served by a
  point tool, and their feedback will not validate the connected-system premise).
- Anyone who needs a hard production SLA before the Ads Gate and release gates clear.
- Anyone whose data cannot lawfully be used in a pilot.

---

## B. Pilot onboarding journey

### The journey (7 steps)

1. **Discovery conversation** — 30 minutes, structured. Use the interview guide.
   Decide *together* whether the fit is real. A "not now" is a valid outcome.
2. **Fit decision** — record in the pipeline (§D). Do not proceed on politeness.
3. **Workspace setup** — the pilot workspace is created and configured (below).
4. **Guided first session** — 45 minutes, shared screen. The owner completes their
   first real task (e.g. add three customers, raise one invoice) with guidance.
5. **Week 1 check-in** — what worked, what confused, what is missing.
6. **Weekly check-ins (weeks 2–6)** — usage review + structured feedback.
7. **Exit interview** — retention signal, willingness to pay, testimonial (if earned).

### Workspace setup checklist

- [ ] Business created; name, industry, currency set.
- [ ] Owner account created; role confirmed as owner.
- [ ] Team members invited at the correct roles (owner / admin / manager / team_lead / staff).
- [ ] Modules the business needs are enabled for their plan tier.
- [ ] Opening balances entered (or explicitly deferred, and recorded as deferred).
- [ ] First real records entered *by the customer* — not by us. Their data teaches
      them the product and teaches us the friction.
- [ ] Support channel confirmed (see below).
- [ ] Written expectation set: what is available now vs. still being developed.

### Sample-data / demo mode

There is **no demo-data mode in the product today** — this is recorded honestly as
a gap, not presented as a feature. Until it exists, demonstrations use a
**separately created demo workspace**, never a live customer's tenant, and never
the customer's own records in a shared session. The demo workspace is a normal
tenant containing only synthetic data.

Rules that must hold when demo mode is built (acceptance criteria):
1. Demo data lives in its own tenant and can never be written into a customer tenant.
2. A customer workspace contains **zero** synthetic rows unless the customer asks.
3. Demo data is clearly labelled as sample in the UI.
4. Deleting the demo workspace removes all of its data.

### First-week guide (outline)

Day 1 — get your business in: company details, team, the customers you already have.
Day 2 — your pipeline: the deals you are actually working.
Day 3 — money: one real invoice, watch it move through the finance surfaces.
Day 4 — work: the tasks and projects your team is running.
Day 5 — the picture: open the Executive Cockpit and read your own business back.

### Support and feedback channel

- One named contact on our side per pilot business.
- One channel (email or a shared thread) per pilot business — not a support desk.
- A weekly 20-minute call, same slot.
- A short structured feedback form after each week (five questions, §D).

---

## C. Customer-facing materials

### The product explanation (one paragraph)

> Avenize is one connected system for running a business. Your customers, deals,
> projects, invoices, cash, people and stock live in one place, so the numbers on
> your dashboard are the same numbers your team is working from. It is built for
> owners who are tired of stitching five tools together and still not knowing how
> the business is actually doing.

### Benefits by function

| Function | What the pilot business gets |
|---|---|
| Sales | CRM, leads, quotes, orders, requests in one pipeline |
| Delivery | Projects, tasks, calendar, approvals with clear ownership |
| Finance | Invoices with VAT/WHT, payments, budgets, cash-flow visibility |
| People | Team records, roles, attendance, leave, payroll surfaces |
| Operations | Inventory, vendors, purchase orders |
| Leadership | Executive Cockpit: business health, what needs attention, next best action |

### Pricing hypothesis — **UNVALIDATED**

Marked clearly as a hypothesis to be tested in discovery, not a commitment.

Avenize's canonical published tiers (per month, billed monthly / yearly):

| Tier | Monthly | Yearly | Positioned for |
|---|---|---|---|
| Starter | ₦15,000 | ₦150,000 | One person, simple operation |
| Team | ₦48,000 | ₦480,000 | A small team working together |
| Business | ₦112,000 | ₦1,120,000 | Multiple teams and departments |
| Pro | ₦186,000 | ₦1,860,000 | A growing, complex organisation |
| Scale | ₦380,000 | ₦3,800,000 | Large or multi-subsidiary operations |

**Hypotheses to test in discovery (record the answers, do not lead them):**
- H1: the pilot business's willingness-to-pay sits at Team or Business, not Starter.
- H2: annual billing is preferred when the yearly saving is explained.
- H3: value is judged by *replaced tools* ("what does this let me cancel?").
- H4: the connected-system premise is the reason to switch, not any single module.

### Frequently asked questions

**Is it ready for production?**
Not certified yet. Avenize is in a controlled pilot. Security and release gates
are open, and we will tell you exactly what that means for your data before you
put anything real into it.

**Where does my data live?**
In a managed Postgres database with row-level security: one business can never see
another's rows. Files are private and access is authorised per request.

**Can I get my data out?**
Yes — export is part of the product. (Confirm the exact export surface with the
pilot contact before promising a format.)

**What happens at the end of the pilot?**
You decide. We ask for your honest assessment, and you keep using it on whatever
commercial terms we have agreed — or you walk away. No lock-in.

**What do you want from me?**
Weekly feedback for 4–6 weeks and permission to learn from how you actually use it.

---

## D. Pilot measurement

A simple pipeline, tracked honestly. **10 qualified pilot businesses is the target;
10 sign-ups is not the same thing.**

| Stage | Definition | Target |
|---|---|---|
| Approached | A named business we contacted | 40 |
| Discovery completed | A structured conversation happened | 20 |
| Qualified | Fits §A and is interested | 12 |
| Invited | Invitation sent | 12 |
| Accepted | Agreed to pilot | 10 |
| Onboarded | Workspace configured, first real records entered | 10 |
| Weekly active | Used it in the last 7 days | ≥7 |
| Retained at week 6 | Still using it, willing to pay | ≥5 |

**Per-business metrics:** features actually used; user-reported problems (verbatim);
retention; willingness to pay (number, not a sentiment).

**Weekly feedback form (5 questions):**
1. What did you do in Avenize this week that you could not do last week?
2. What confused you or got in your way?
3. What did you have to go outside Avenize to do?
4. If you had to stop using it tomorrow, what would you miss most?
5. Would you pay for this today? If yes, how much, and for which tier?

**Rules:** record what happened, including refusals and silence. Never report an
approach as a conversation, an interest as a pilot, or an estimate as a result.

---

## What is NOT done

- No customer contacted. No invitation sent. No commitment made.
- No demo-data mode exists yet (gap recorded, acceptance criteria set in §B).
- No pricing validated. §C is a hypothesis.
- Avenize is not production-certified; the pilot must be run with that stated.
