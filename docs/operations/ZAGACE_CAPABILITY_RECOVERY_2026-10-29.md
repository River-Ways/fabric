# Zagace capability recovery — alternative-source research

**Date:** 2026-10-29
**Status of primary source:** Tavily still returns **HTTP 432** (`exceeds your plan's set usage limit`) on both search and extract. Research access is **not** restored.
**Method:** alternative sources only. No claim below is from recollection.

---

## 1. Why the primary source failed, and what the alternatives were

| source | result |
|---|---|
| Tavily search | **BLOCKED** — HTTP 432, plan usage limit |
| `zagace.com` (apex) | **BROKEN** — resolves to `192.168.9.43`, a **private RFC1918 address** |
| `www.zagace.com` | **403** — Cloudflare `error code: 1002` ("DNS points to prohibited IP") |
| Wayback Machine | **WORKED** — 2014–2017 snapshots recovered |
| GitHub / npm / PyPI | no relevant results (only the surname "Zagaceta") |
| DuckDuckGo HTML | **BLOCKED** — bot challenge (`anomaly`/`challenge` markers) |

### The apex-domain finding is itself a datum
`192.168.9.43` is not a sandbox artifact. Verified against **two independent
public resolvers**:

```
Cloudflare DoH  -> 192.168.9.43
Google DoH      -> 192.168.9.43
```

Other domains resolved normally in the same session (`example.com` →
`104.20.23.154`), so the resolver was not poisoned. Cloudflare answers with
error 1002 precisely because the apex points at a non-routable address. **Zagace's
own site is currently misconfigured.** That is a fact about the present state of
the company, not about its 2016–2017 product.

---

## 2. What the sources establish (with citations)

### 2.1 Company and positioning
> "Zagace is a provider of cutomized business solutions dubbed zag apps that have
> ERP (Enterprise Resource Planning) capability."

> "Management platform for companies, entrepreneurs (ERP and CRM capabilities in breed)"

> "Custom for over 16 different industries"

> "Intuitive Zag Apps for 41 different countries, across 4 continents in 8 languages"

> "Zagace Limited © 2016 All Rights Reserved"

*Source:* `zagace.com/about`, Wayback snapshot 2016-02-09
(`https://web.archive.org/web/20160209154530/https://zagace.com/about`).

### 2.2 The central architectural idea — installable app bundles
This is the distinctive claim, and the source states it concretely:

> "To use Zagace you create an account on www.zagace.com as a business
> administrator. Once you have set up your account & created a company, you
> install a zag app from our zag app store into your zagace account."

> "A zag app is a full business system comprised of accounting, payroll,
> marketing, etc all bundled based on our understanding of different types of
> businesses. For example a user whose name is 'john' signs up on zagace as a
> business administrator and then creates a company 'bomba'. 'John' can visit our
> app store and install a zag app for a law firm, barbershop or even a
> supermarket into their account."

*Source:* same about page, 2016-02-09.

So the unit of delivery is an **industry-specific bundle**, not a module the user
assembles. The account exists first; the vertical app is installed into it.

### 2.3 Three user types
> "Business Administrator — These are any individuals with administrative
> authority over a company. They have access to the enterprise section of zagace"

> "General Users — Allows business owners test and try out zagace without having
> to provide their data"

> "Job Seeker — Allows for job seekers to mantain a single profile which they can
> apply for multiple jobs, multiple companies which use zagace enterprise section.
> interviews can be scheduled"

*Source:* same about page. The Job Seeker is a **cross-company** role: one
profile, applications to multiple companies on the platform.

### 2.4 The system "Zags" (feature inventory)
From the same page: Mail, Storage, Events, Accounting, Personnel (leaves, expense
claims, monthly payroll "integrate it with accounting"), Web, Support ("capture
incoming emails with support requests… tag and allocate them to your team", plus
"service and maintenance contracts and schedules"), Reach Out & Marketing ("bulk
emails and sms"), Stock Management, Sales ("Leads or Customers… Newsletters…
Quotations… when they place an order"), Manufacturing & Inventory ("Production
Planning Tool… convert your raw materials to finshed goods"), To Do, Project
("time log entries for work done against tasks"), Buying ("inventory warehouses…
Batchwise or by Serial Numbers… Material Requests… Purchase Orders… Purchase
Receipts"), Notes.

### 2.5 The app store (the vertical catalogue)
*Source:* `zagace.com/apps/zagappstore`, Wayback snapshot 2017-03-18
(`https://web.archive.org/web/20170318170232/https://zagace.com/apps/zagappstore`).

Filters: **Country** (`Kenya`, `USA`, `The rest of the World`) and **Industry**.
The catalogue lists ~30 vertical apps, each tagged with an industry:

| app | industry |
|---|---|
| Fruita | Textiles / Manufacturing — **$5.99** |
| HR Boombastic | Music / Service Providers |
| CEL Print | Book publishing |
| Clean Shave | Barber shop |
| Stylize | Salon |
| eFood | Food processing |
| Comcate | ISP |
| Bradio | Radio stations |
| SafeCom | Hospital management |
| BidHold | Property management |
| SuperSup | Distribution |
| RestE | Hotel management and lodges |
| iSafari | Tours and safaris |
| iJenga | Construction |
| Tetea | Law firms |
| Encoode | Web developers |
| SimuCom | Retailers / Electronics resellers |
| Askhere | Consultancy |
| Connector | Engineering services |
| Linder | Security companies |
| Rembeshar | Interior design |
| RangiHead | Graphic design and animation |
| InaCyber | Cyber cafés |
| Stimerz | Electrical |
| MoveThem | Transportation |
| Commer | Large industrial plants |
| Fayider | Micro-finance institutions |
| MotoUza | Car sales |
| General App | "A demo" |

Two further observations from the store: the pricing model is **per-app**
($5.99 shown on Fruita), and there is a **"Request Recommendation"** form
(name/email) — a sales-assist path rather than pure self-serve.

### 2.6 Uncertainty (recorded as the directive requires)
- **Vintage.** All recovered content is **2016–2017**. Snapshots from 2014–2015
  are `302` redirects only. **Nothing establishes the product after 2017**, and
  the apex domain is currently misconfigured. Any current-state claim would be
  unsupported.
- **Company scale.** "41 countries, 4 continents, 8 languages" is **marketing
  copy on their own site**, not independently corroborated. Treat as a claim.
- **Pricing.** Only one price ($5.99) was observable; the full pricing page
  (`/pricing`) has no usable snapshot (`403`/none).
- **Depth.** These are marketing pages. They establish **intent and surface
  area**, not implementation depth. A feature's presence in this inventory does
  not mean it was built well, or at all.

---

## 3. Avenize comparison (code-verified, not asserted)

The Avenize column is the one that decides what to build, so it is verified
against the repository rather than taken from the Zagace page's framing.

| Zagace capability | Avenize | Evidence |
|---|---|---|
| Installable **industry app bundles** from a store | **MISSING** | No app-store concept. `module_status`/`module_plan_tiers` gate modules by plan tier, not by installed vertical |
| ~30 **industry-specific verticals** | **PARTIAL** | `src/lib/industryTemplates.ts` — 12 templates (construction, real_estate, manufacturing, retail, professional_services, hospitality, healthcare, education, logistics, technology, marketing_agency, other). Templates seed **tool selection**, not a full business system |
| **ERP + CRM combined** | **WORKING** | `deals`/`contacts` (CRM) + `invoices`, `journal_entries`, `payroll_*` (ERP) |
| Accounting | **PARTIAL** | `journal_entries`/`journal_lines`/`get_trial_balance`/`create_journal_entry` (010); **and see §4** |
| Personnel (leave, expense claims, payroll) | **WORKING** | `leave_requests`, `expense_claims`, `payroll_runs`/`payroll_entries` |
| Sales (leads, quotes, orders) | **WORKING** | `leads`, `quotes`, `sales_orders`; the demand-capture chain |
| Buying (warehouses, serial/batch, PO, receipts) | **PARTIAL** | `vendors`, `purchase_orders`, `purchase_order_items`, `goods_receipts`; `serial_number` columns on several tables (031/034/039). **No dedicated warehouse entity** |
| Manufacturing & inventory (production planning) | **PARTIAL** | `inventory`, `stock_movements`, `products`. No production-planning / BOM concept found |
| Projects + time logs | **WORKING** | `projects`, `tasks`, `time_entries` |
| Support (incoming email → tickets, contracts) | **WORKING** | `tickets`; `legal_contracts` + `ContractExpiring` detector |
| Reach Out & Marketing (bulk email/SMS) | **PARTIAL** | `email_campaigns`, `email_contacts`, `Campaigns.tsx`, `send-sms` edge fn. **No segmentation table** |
| Job Seeker: one profile → **multiple companies** | **PARTIAL** | `job_postings` + `job_applications` (032) are **business-scoped**. The cross-company job-seeker role does not exist |
| Trial **without providing data** | **WORKING** | `business_entitlements.trial_ends_at` + `TrialBanner` |
| Mail / Storage / Events / Notes | **WORKING** | `chat_*`, `documents`, `events`, `knowledge` |
| Multi-country / multi-currency / multi-language | **WORKING** | `LocaleContext` (40 languages), currency handling, `subsidiaryBusinessProfile` country/currency/locale/timezone |

### The honest headline
The **one** genuinely distinctive Zagace capability Avenize lacks is the
**installable industry app-bundle model** — account first, then install a
vertical app that is a *complete business system*, priced per app. Avenize's
closest analogue (`industryTemplates.ts`) seeds a **tool selection**; it does not
install a vertical. Everything else on Zagace's list is either already WORKING or
PARTIAL in Avenize, and several items the earlier ChatGPT analysis flagged as
gaps (inventory, payroll) are in fact WORKING.

---

## 4. Recommendation — and why I built nothing

**Do not build an app store now.** Reasons, in order:

1. **It is a distribution model, not a capability.** Avenize already reaches
   industry fit through `industryTemplates` + module entitlement. An app store
   adds packaging, per-app pricing, install/uninstall state and a catalogue
   surface — a large product commitment whose value depends on having many
   verticals to sell, which is a go-to-market problem before it is an
   engineering one.
2. **The release is NO-GO.** The instruction is explicit that feature expansion
   is frozen until the gates close. Building a store on a chain that cannot be
   applied is building on sand.
3. **The evidence is 2016–2017 marketing copy** from a company whose domain is
   currently misconfigured. It establishes that Zagace *positioned* this way; it
   does not establish that the model worked. Copying an unvalidated model on weak
   evidence is the opposite of the evidence discipline this workstream requires.

**The defensible item** is the **Job Seeker** cross-company role, which is
genuinely absent and is a real, bounded product question: should a person's
profile be able to span businesses? That is a **product decision** for the CEO,
not something to implement speculatively — and it touches cross-tenant identity,
which is security-sensitive.

---

## 5. Deliverables status

| deliverable | status |
|---|---|
| Zagace capability recovery via alternative sources | **PASS** — 2 content snapshots, quoted, cited |
| Primary-source failure explained | **PASS** — Tavily 432 + apex DNS misconfiguration, verified via 2 DoH resolvers |
| Avenize comparison column | **PASS** — code-verified, not asserted |
| Correcting the earlier gap framing | **PASS** — inventory/payroll are WORKING, not gaps |
| Implementation slice | **NOT ATTEMPTED** — deliberately; see §4 |
| Current-state Zagace claims | **NOT VERIFIED** — nothing after 2017 is supported |

No code changed. No production write, migration, deploy, merge or billing
change. Ads Gate **NO-GO**; production freeze intact.
