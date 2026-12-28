# Avenize Public Website — Page Purpose & Content Architecture

**Status:** Architecture baseline; not implementation or release evidence  
**Baseline:** `main` at `ee853666ec98fde08273db0f83dad35f6829b227`  
**Scope:** The 50 public-hostname URLs discovered in the 28 December 2026 OpenSEO audit/site map. Authenticated `/app/*` routes are not part of this public SEO page set and must remain behind their existing authorization gates.

## Global page contract

Every substantive public page must have:
- One clear audience, search intent, purpose, and primary visitor action.
- At least **six meaningful, page-specific content sections** (seven preferred where they add value). Header, navigation, footer, cookie banner, and repeated generic CTA strips do not count.
- A unique, descriptive title, meta description, H1, self-referencing canonical where the page is intended to rank, and coherent H2/H3 hierarchy.
- Useful initial HTML or verified rendered HTML; important content must not exist only in a client-side state that crawlers cannot see.
- Contextual internal links to relevant next steps and related pages.
- Claims grounded in current product behavior, published pricing, legal review, or clearly labelled limitations. No fabricated customer stories, feature promises, certifications, integrations, or performance outcomes.

**Page-specific exception:** signup, booking and contact are conversion/service journeys. Their six sections are concise decision-support or workflow regions, not six long SEO paragraphs. Legal pages use six or seven substantive legal clauses/sections. Do not add filler to meet the count.

## Audit parameters to record for every URL

1. HTTP status and redirect destination.
2. Rendered title and meta description (unique and within useful display lengths).
3. H1 count and H2/H3 order.
4. Rendered main-content word count and section count (minimum six meaningful sections).
5. Canonical target; self-canonical for independently indexable pages.
6. Robots/indexability directive and sitemap inclusion.
7. Internal links, crawl depth, orphan status, and link destinations.
8. Mobile rendering, visible CTA, accessibility basics, and page purpose/action match.

Record separate results for **raw HTML** and **JavaScript-rendered HTML** whenever they differ. A warning from a non-rendered crawl is not proof of a live rendering defect.

## Page inventory and required architecture

### 1. Homepage — `/`
**Purpose:** Explain Avenize's business operating system proposition to first-time visitors and route qualified visitors to product understanding, pricing, and signup.  
**Audience / intent:** Owners, founders, managers and teams exploring how to connect business operations.  
**Primary action:** Get started; secondary action: explore how it works/pricing.  
**Required sections (7):**
1. Clear positioning hero: business problem, Avenize promise and primary CTA.
2. The cost of disconnected business work: customer, money, people and execution context.
3. How the connected operating model works: records, relationships, ownership and next steps.
4. Core business areas: customers/CRM, finance, people, projects/tasks, operations and intelligence (only current capabilities).
5. Role-based value: owner, manager, team lead and specialist.
6. Trust and operating boundaries: security overview, permissions, data separation and links to detailed evidence.
7. Getting started: setup expectations, pricing path, FAQs and final CTA.

### 2. Pricing — `/pricing`
**Purpose:** Help a buyer understand plans, prices, limits, billing terms and the right next step before signup.  
**Audience / intent:** High-intent visitors comparing cost and fit.  
**Primary action:** Choose a plan and proceed to the verified signup/checkout flow.  
**Required sections (7):**
1. Pricing promise and currency/billing context.
2. Plan comparison with exact current entitlements and limits.
3. Feature/module availability by plan.
4. Billing frequency, taxes, renewal and payment terms.
5. Who each plan is suited to and how to choose.
6. FAQs covering seats, upgrades, cancellation, trials/discounts only if actually offered.
7. Purchase readiness, secure checkout explanation and support/contact route.

### 3. Security — `/security`
**Purpose:** Explain Avenize's actual security architecture and distinguish implemented controls from work still under verification.  
**Audience / intent:** Buyers, administrators and reviewers assessing trust.  
**Primary action:** Review security details or contact the appropriate verified channel.  
**Required sections (7):**
1. Security posture and scope.
2. Identity, authentication and session protections.
3. Tenant isolation, database RLS and authorization boundaries.
4. Privileged access and River Ways platform administration boundary.
5. Data handling, storage, encryption and secrets (only verified claims).
6. Auditability, incident handling, backups and operational controls (state evidence/status).
7. Security FAQs, limitations and responsible contact route.

### 4. Feature pages

#### 4.1 CRM — `/features/crm`
**Purpose:** Explain how customer records, leads, opportunities and follow-up relate to the wider business.  
**Audience / intent:** Sales and customer-facing teams evaluating CRM software.  
**Primary action:** Explore Avenize or start a workspace.  
**Sections (6):** 1. CRM outcome and audience; 2. Contacts, leads and account context; 3. Opportunities and pipeline; 4. Follow-ups, tasks and ownership; 5. Connections to finance, delivery and service; 6. Setup, limits, FAQs and CTA.

#### 4.2 Finance — `/features/finance`
**Purpose:** Explain the finance workflows Avenize supports and their relationship to business activity.  
**Audience / intent:** Owners and finance teams evaluating financial operations software.  
**Primary action:** Review plans or start.  
**Sections (6):** 1. Finance overview; 2. Invoices and receivables; 3. Expenses, payables and approvals; 4. Cash visibility and budgets; 5. Links to sales, projects and operations; 6. Controls, plan availability, FAQs and CTA.

#### 4.3 Inventory — `/features/inventory`
**Purpose:** Explain stock and inventory visibility for businesses that manage products, locations or supplies.  
**Audience / intent:** Retail, distribution, procurement and operations teams.  
**Primary action:** Explore inventory workflows.  
**Sections (6):** 1. Inventory problem and outcomes; 2. Items, stock records and locations; 3. Purchasing and replenishment; 4. Movement, adjustments and traceability; 5. Connections to sales, procurement and finance; 6. Fit, availability, FAQs and CTA.

#### 4.4 Accounting — `/features/accounting`
**Purpose:** Describe accounting-related records and workflows without implying unsupported statutory or professional-accounting coverage.  
**Audience / intent:** Owners and finance/accounting users.  
**Primary action:** Check plan fit and product scope.  
**Sections (6):** 1. Accounting scope and boundaries; 2. Financial records and chart/ledger concepts where implemented; 3. Invoices, expenses and payments; 4. Reconciliation and reporting only where supported; 5. Relationship to finance and approvals; 6. Limitations, availability, FAQs and CTA.

#### 4.5 People — `/features/people`
**Purpose:** Explain staff, roles and people operations workflows.  
**Audience / intent:** Owners, HR and team managers.  
**Primary action:** Explore people management.  
**Sections (6):** 1. People operations overview; 2. Employee/staff records and organization structure; 3. Roles, access and accountability; 4. Attendance, leave and HR workflows where available; 5. Connections to work, approvals and payroll; 6. Privacy boundaries, plan fit, FAQs and CTA.

#### 4.6 Projects — `/features/projects`
**Purpose:** Show how projects connect delivery, owners, milestones, dependencies and business outcomes.  
**Audience / intent:** Operations and project leaders.  
**Primary action:** Explore project workflows.  
**Sections (6):** 1. Project visibility problem; 2. Project setup and ownership; 3. Milestones, dependencies and delivery; 4. Resources, costs and risk context; 5. Connections to tasks, customers and finance; 6. Reporting, plan availability, FAQs and CTA.

#### 4.7 Tasks — `/features/tasks`
**Purpose:** Explain work assignment, accountability, due dates and follow-through.  
**Audience / intent:** Teams seeking clearer execution.  
**Primary action:** Start using Avenize.  
**Sections (6):** 1. Task clarity and ownership; 2. Creating and assigning work; 3. Due dates, priorities and status; 4. Approvals, comments and collaboration; 5. Connection to projects and business records; 6. Usage, availability, FAQs and CTA.

#### 4.8 Automations — `/features/automations`
**Purpose:** Explain repeatable workflow automation and its real supported triggers/actions.  
**Audience / intent:** Operations managers seeking consistency and reduced manual follow-up.  
**Primary action:** Review automation availability and setup.  
**Sections (6):** 1. When automation helps; 2. Trigger-condition-action model; 3. Supported workflow examples; 4. Ownership, approvals and human oversight; 5. Run history, failures and recovery; 6. Availability, guardrails, FAQs and CTA.

### 5. Signup — `/signup`
**Purpose:** Move a new user into the correct account/workspace creation flow without confusing customer access with River Ways platform administration.  
**Audience / intent:** Visitors ready to create or join an Avenize workspace.  
**Primary action:** Continue to the verified signup flow.  
**Required regions (6):** 1. Signup value and clear route; 2. Create versus join an existing business; 3. Required account details; 4. Email verification and recovery expectations; 5. Privacy, security and customer/platform-admin boundary; 6. Help, terms and next-step confirmation.  
**Indexing note:** This URL currently redirects to `app.avenize.com/signup` in the audit. Verify redirect, canonical and sitemap policy; do not build six SEO paragraphs on a redirecting authentication endpoint.

### 6. Booking — `/book`
**Purpose:** Let a qualified visitor request or book a real consultation/appointment using the currently supported booking mechanism.  
**Audience / intent:** Visitors who need a guided conversation before adopting Avenize.  
**Primary action:** Complete a real booking request.  
**Required regions (6):** 1. Who the consultation is for; 2. What can be discussed; 3. What information to prepare; 4. Available booking method and transparent availability; 5. What happens after submission; 6. Privacy, rescheduling/cancellation and contact fallback.  
**Indexing note:** Render the real booking interface and unique page metadata; never imply a confirmed appointment before provider confirmation.

### 7. Alternatives hub — `/alternatives`
**Purpose:** Help visitors identify alternatives by business need and compare categories fairly.  
**Audience / intent:** Searchers evaluating alternatives to existing business software.  
**Primary action:** Open a relevant, substantive comparison.  
**Sections (7):** 1. What “alternative” means by use case; 2. Evaluation framework; 3. CRM alternatives; 4. Work/project alternatives; 5. ERP/business-suite alternatives; 6. Questions to ask before switching; 7. Comparison links, caveats and CTA.

#### 7.1 Avenize alternative to Asana — `/alternatives/asana`
**Purpose:** Help Asana evaluators decide whether they need work management alone or broader connected operations.  
**Sections (6):** 1. Search-intent answer; 2. Asana's core fit; 3. Avenize's intended scope; 4. Side-by-side workflow criteria; 5. Migration/selection checklist and trade-offs; 6. FAQs, sources and next step.

#### 7.2 Avenize alternative to ClickUp — `/alternatives/clickup`
**Purpose:** Compare task/workspace-centered work management with Avenize's broader operating model.  
**Sections (6):** 1. Direct answer; 2. ClickUp's core fit; 3. Avenize's intended fit; 4. Feature/workflow comparison; 5. Decision and migration considerations; 6. FAQs, evidence and CTA.

#### 7.3 Avenize alternative to HubSpot — `/alternatives/hubspot`
**Purpose:** Help CRM/customer-platform evaluators understand whether broader operational context is a requirement.  
**Sections (6):** 1. Direct answer; 2. HubSpot's customer-platform strengths; 3. Avenize's wider operating scope; 4. CRM, service and operations comparison; 5. Fit, integrations and trade-offs; 6. FAQs, evidence and CTA.

#### 7.4 Avenize alternative to Monday.com — `/alternatives/monday`
**Purpose:** Compare work management and connected business operations for teams considering Monday.com.  
**Sections (6):** 1. Direct answer; 2. Monday.com's product scope; 3. Avenize's product scope; 4. Work, CRM, finance and people criteria; 5. Best-fit scenarios and limitations; 6. FAQs, evidence and CTA.

#### 7.5 Avenize alternative to Odoo — `/alternatives/odoo`
**Purpose:** Help businesses evaluate an Odoo alternative against configuration, implementation and connected-workflow needs.  
**Sections (7):** 1. Direct answer; 2. Odoo's modular ERP approach; 3. Avenize's operating model; 4. Application breadth and workflow comparison; 5. Configuration, ownership and implementation considerations; 6. Local billing, support and migration questions where evidenced; 7. Fit matrix, FAQs, sources and CTA.

#### 7.6 Avenize alternative to Salesforce — `/alternatives/salesforce`
**Purpose:** Compare a CRM/customer platform ecosystem with a business-wide operating system proposition.  
**Sections (6):** 1. Direct answer; 2. Salesforce's CRM/platform scope; 3. Avenize's connected scope; 4. Sales, service, finance and operations criteria; 5. Complexity, ecosystem and fit trade-offs; 6. FAQs, sources and CTA.

#### 7.7 Avenize alternative to Zoho — `/alternatives/zoho`
**Purpose:** Help buyers compare Avenize with Zoho's broad suite of business applications.  
**Sections (6):** 1. Direct answer; 2. Zoho suite overview; 3. Avenize operating model; 4. App-by-app versus connected-workflow comparison; 5. Selection and migration checklist; 6. FAQs, sources and CTA.

### 8. Answers hub — `/answers`
**Purpose:** Provide a navigable, trustworthy answer library for product, category, security and operational questions.  
**Audience / intent:** Question-led searchers and AI answer engines.  
**Primary action:** Read a relevant answer and continue to a supporting product/resource page.  
**Sections (7):** 1. What this answer library covers; 2. What is Avenize; 3. Business operating systems; 4. Product and workflow questions; 5. Security, privacy and governance; 6. Organization and multi-company questions; 7. Browse by topic, related resources and CTA.

#### 8.1 What is Avenize? — `/answers/what-is-avenize`
**Purpose:** Give a concise, canonical definition of Avenize and its intended audience/scope.  
**Sections (6):** 1. One-sentence definition; 2. Business problems addressed; 3. What the platform connects; 4. Who uses it and role boundaries; 5. What it is not / capability limits; 6. FAQs and next steps.

#### 8.2 Who is Avenize for? — `/answers/who-is-avenize-for`
**Purpose:** Help visitors identify whether their role and business needs fit Avenize.  
**Sections (6):** 1. Direct audience answer; 2. Owners/founders; 3. Managers/team leads; 4. Employees/specialists; 5. Business types and readiness considerations; 6. Access model, FAQs and CTA.

#### 8.3 What is a business operating system? — `/answers/business-operating-system`
**Purpose:** Explain the category in plain language and define useful evaluation criteria.  
**Sections (6):** 1. Direct definition; 2. How it differs from disconnected tools; 3. Core business domains; 4. Shared records, permissions and workflows; 5. Evaluation checklist; 6. Examples, FAQs and related reading.

#### 8.4 How does Avenize approach security? — `/answers/avenize-security`
**Purpose:** Answer security questions at a plain-language level and link to detailed controls.  
**Sections (6):** 1. Direct answer and scope; 2. Authentication and authorization; 3. Tenant isolation and RLS; 4. Privileged operations and audit trail; 5. Known limits and what is not a certification; 6. Security page, privacy link and contact route.

#### 8.5 How is Avenize different from a CRM? — `/answers/avenize-vs-crm`
**Purpose:** Clarify category differences for CRM-intent searchers.  
**Sections (6):** 1. Direct answer; 2. What a CRM normally manages; 3. What broader operations add; 4. How Avenize connects customer work to other domains; 5. When a CRM alone may be enough; 6. Comparison links and FAQs.

#### 8.6 Can Avenize support multiple companies or subsidiaries? — `/answers/multi-subsidiary`
**Purpose:** Explain multi-entity organization needs and the actual supported boundaries.  
**Sections (6):** 1. Direct answer; 2. Parent/subsidiary concepts; 3. Entity-specific records and access; 4. Shared oversight and governance; 5. Plan/availability and current limitations; 6. FAQs and contact/next step.

#### 8.7 Can Avenize replace multiple business apps? — `/answers/replace-multiple-business-apps`
**Purpose:** Help buyers assess consolidation without promising every specialist tool can be replaced.  
**Sections (6):** 1. Direct answer; 2. Why businesses accumulate apps; 3. Workflows Avenize may connect; 4. Specialist tools that may still be needed; 5. Safe consolidation checklist; 6. FAQs and next step.

### 9. Comparisons hub — `/compare`
**Purpose:** Offer fair, evidence-led comparisons for buyers with active vendor-evaluation intent.  
**Audience / intent:** Searchers using “Avenize vs [product]” or comparing software.  
**Primary action:** Open a specific comparison and then review product/pricing fit.  
**Sections (7):** 1. Comparison methodology and date; 2. Platforms covered; 3. Comparison dimensions; 4. Product-scope differences; 5. Implementation and total-fit considerations; 6. How to evaluate objectively; 7. Individual comparisons, sources and CTA.

#### 9.1 Avenize vs Asana — `/compare/avenize-vs-asana`
**Purpose:** Help buyers compare Avenize and Asana on work management versus connected business operations.  
**Sections (6):** 1. Executive answer; 2. Product positioning and intended users; 3. Capability/workflow comparison; 4. Strengths, limitations and best-fit cases; 5. Questions to decide between them; 6. Sources, update date and next step.

#### 9.2 Avenize vs ClickUp — `/compare/avenize-vs-clickup`
**Purpose:** Compare Avenize and ClickUp for teams deciding between work productivity and wider business context.  
**Sections (6):** 1. Executive answer; 2. Product scope; 3. Tasks/projects and connected records; 4. Collaboration, automation and reporting; 5. Best-fit scenarios and trade-offs; 6. Sources, FAQs and next step.

#### 9.3 Avenize vs HubSpot — `/compare/avenize-vs-hubspot`
**Purpose:** Compare Avenize's operating scope with HubSpot's customer-platform focus.  
**Sections (6):** 1. Executive answer; 2. Product scope; 3. CRM, marketing, sales and service workflows; 4. Wider finance/people/operations context; 5. Best-fit scenarios and trade-offs; 6. Sources, FAQs and next step.

#### 9.4 Avenize vs Monday.com — `/compare/avenize-vs-monday`
**Purpose:** Compare business operating context with Monday.com's work management approach.  
**Sections (6):** 1. Executive answer; 2. Product scope; 3. Work/project experience; 4. Customer, finance and people connections; 5. Best-fit scenarios and trade-offs; 6. Sources, FAQs and next step.

#### 9.5 Avenize vs Odoo — `/compare/avenize-vs-odoo`
**Purpose:** Compare operating model, modularity and implementation approach for ERP/business-suite buyers.  
**Sections (7):** 1. Executive answer; 2. Product and architecture overview; 3. Business-domain coverage; 4. Configuration and implementation model; 5. Data, integrations and operational ownership; 6. Best-fit scenarios and trade-offs; 7. Sources, date, FAQs and next step.

#### 9.6 Avenize vs Salesforce — `/compare/avenize-vs-salesforce`
**Purpose:** Help buyers distinguish a broad CRM/customer platform from a connected business operating model.  
**Sections (6):** 1. Executive answer; 2. Product scope; 3. CRM and customer lifecycle; 4. Finance, people and operations context; 5. Best-fit scenarios and trade-offs; 6. Sources, FAQs and next step.

#### 9.7 Avenize vs Zoho — `/compare/avenize-vs-zoho`
**Purpose:** Compare Avenize's connected operating model with Zoho's multi-application suite.  
**Sections (6):** 1. Executive answer; 2. Suite and product scope; 3. Workflow and domain coverage; 4. Integration/configuration considerations; 5. Best-fit scenarios and trade-offs; 6. Sources, FAQs and next step.

### 10. Privacy — `/privacy`
**Purpose:** Explain what personal and business information is processed, why, with whom, and what rights/choices users have.  
**Audience / intent:** Users, prospects, customers and compliance reviewers.  
**Primary action:** Understand privacy practices or submit a rights request through a verified channel.  
**Sections (7):** 1. Controller/operator identity and scope (confirm legal entity before publication); 2. Information collected; 3. Purposes and lawful bases; 4. Sharing, processors and international transfers; 5. Retention, security and breach handling; 6. User rights and preference controls; 7. Contact, updates and jurisdiction-specific notices.

### 11. Terms — `/terms`
**Purpose:** Set enforceable, accurate conditions for access, workspace use, subscriptions and responsibilities.  
**Audience / intent:** Prospective and existing users/customers.  
**Primary action:** Read and accept only after legal approval.  
**Sections (7):** 1. Contracting entity, acceptance and eligibility; 2. Service description and availability; 3. Accounts, workspaces and authorized users; 4. Subscriptions, billing, renewals and cancellation; 5. Customer data, acceptable use and IP; 6. Disclaimers, liability, suspension and termination; 7. Governing law, disputes, notices and amendments.  
**Release gate:** Legal review and contracting entity particulars must be confirmed against River Ways Enterprise/CAC records before this page is treated as final.

### 12. Cookies — `/cookies`
**Purpose:** Explain cookies and similar technologies, their purposes, consent choices and how to change preferences.  
**Audience / intent:** Visitors and users managing privacy preferences.  
**Primary action:** Make or change a consent choice.  
**Sections (7):** 1. What cookies and similar technologies are; 2. Strictly necessary storage; 3. Analytics technologies; 4. Advertising/marketing technologies; 5. Third-party providers and retention; 6. Consent, withdrawal and browser controls; 7. Policy updates and contact.

### 13. Contact — `/contact`
**Purpose:** Route a visitor to a real, monitored contact/help channel and set expectations.  
**Audience / intent:** Prospects, customers and people needing assistance.  
**Primary action:** Use a verified support or enquiry route.  
**Sections (6):** 1. Choose the reason for contact; 2. Product and sales enquiries; 3. Existing customer support route; 4. Security/privacy/legal reporting route; 5. Response expectations and information not to send; 6. Help resources and verified fallback channel.  
**Release gate:** Do not publish an unmonitored form or invent response-time promises. Current component says a verified contact form is being prepared; resolve that service gap before claiming direct form submission.

### 14. Knowledge / Help Center — `/knowledge`
**Purpose:** Help users find product guidance and solve common setup and usage questions.  
**Audience / intent:** Existing users and prospects seeking support documentation.  
**Primary action:** Search or open a relevant help article.  
**Sections (6):** 1. Help-center search and getting started; 2. Account and workspace access; 3. Customers, sales and CRM; 4. Finance, people and work modules; 5. Security, privacy and troubleshooting; 6. Contact/escalation and article feedback.  
**Indexing gate:** Verify whether this route is a public help center or an authenticated in-app help page. If authenticated, remove it from public sitemap and apply the correct access/canonical behavior.

### 15. Resources hub — `/resources`
**Purpose:** Organize practical guides, checklists, calculators and learning material that answer business questions.  
**Audience / intent:** Owners and teams researching business operations and growth.  
**Primary action:** Open a useful resource or tool.  
**Sections (7):** 1. Resource-library promise; 2. Diagnose resources; 3. Discover and market-research resources; 4. Plan and decision resources; 5. Measure and finance resources; 6. Learn and operating-system guides; 7. Search/filter, related links and CTA.

#### 15.1 Business operating system guide — `/resources/business-operating-system`
**Purpose:** Provide a practical, non-promotional guide to the business operating system category.  
**Sections (6):** 1. Definition and direct answer; 2. Common operating fragmentation; 3. Core systems and relationships; 4. How to assess readiness; 5. Evaluation checklist and implementation questions; 6. Avenize context, caveats and related resources.

#### 15.2 Odoo alternative for African SMEs — `/resources/odoo-alternative-african-smes`
**Purpose:** Help African SMEs evaluate Odoo and alternatives using locally relevant but evidence-backed considerations.  
**Sections (7):** 1. Direct answer and intended audience; 2. SME operating requirements; 3. Odoo's modular approach; 4. Avenize's current scope and limits; 5. Local currency, tax, payment and support considerations (verify each); 6. Migration and selection checklist; 7. Sources, date, FAQs and next step.

### 16. Growth tools — `/growth`
**Purpose:** Provide practical, honest business-growth calculators and diagnostic tools that help a visitor understand their numbers and next steps.  
**Audience / intent:** Owners and operators looking to diagnose, plan and measure growth.  
**Primary action:** Use a tool and optionally continue into Avenize.  
**Sections (7):** 1. Growth-tool overview and limitations; 2. Business health check; 3. Business metrics and unit-economics toolkit; 4. Growth planning worksheet; 5. Audience/ICP and market questions; 6. Decision clarity and cash checks; 7. How to use results, privacy and next step.  
**Evidence gate:** Clearly distinguish user-entered calculations from benchmarks or market facts; never fabricate industry averages.

### 17. Industry pages

#### 17.1 Professional services — `/industry/professional-services`
**Purpose:** Show how client relationships, engagements, delivery, people and cash can be viewed together in professional-services businesses.  
**Sections (6):** 1. Industry-specific proposition; 2. Client intake and relationship context; 3. Engagement/project delivery; 4. Team capacity and ownership; 5. Billing, expenses and cash visibility; 6. Example workflow, fit limits, FAQs and CTA.

#### 17.2 Construction — `/industry/construction`
**Purpose:** Explain how construction/contracting teams can connect projects, procurement, approvals, resources and financial context.  
**Sections (6):** 1. Industry-specific proposition; 2. Project and site coordination; 3. Procurement, materials and inventory; 4. Approvals, responsibilities and change control; 5. Costs, invoices and cash commitments; 6. Example workflow, fit limits, FAQs and CTA.

#### 17.3 Retail — `/industry/retail`
**Purpose:** Show how retailers/distributors can connect customer demand, sales, stock, purchasing and finance.  
**Sections (6):** 1. Industry-specific proposition; 2. Customer and sales activity; 3. Inventory and location visibility; 4. Purchasing and replenishment; 5. Cash, costs and operational ownership; 6. Example workflow, fit limits, FAQs and CTA.

#### 17.4 Education — `/industry/education`
**Purpose:** Explain how education/training organizations can connect learner/customer records, programmes, teams and administrative operations.  
**Sections (6):** 1. Industry-specific proposition; 2. Enquiries, enrolment and relationships; 3. Programme and delivery coordination; 4. People, attendance and responsibilities; 5. Finance and administrative workflows; 6. Example workflow, fit limits, FAQs and CTA.

## URL and indexability decisions to resolve

- `/signup`: audit saw a 308 redirect to `https://app.avenize.com/signup`; decide whether the marketing-domain redirect belongs in sitemap. Canonical should align with final destination policy.
- `/knowledge`: app route resolves to HelpCenter; determine whether it is public/indexable or authenticated. Do not expose private help content.
- `/book`: route resolves to PublicAppointments; audit's zero-content result must be rechecked with JS rendering and real route behavior.
- `/contact`, `/privacy`, `/terms`, `/cookies`, `/growth`, and industry pages: audit reported generic homepage metadata/canonical and zero content without JS rendering. Verify rendered output before code changes.
- Feature routes: they appear in the sitemap and audit inventory but must be checked against actual router resolution and production responses. Do not infer that a route is working just because it is listed.
- `public/marketing/index.html` contains older homepage language (“The Avenue for Business”), while the product's current public positioning is “Your business, in clear view.” Confirm which HTML entrypoint is actually served and remove stale duplicate copy only after runtime verification.

## Completion criteria

A page is not closed because its content was drafted. For each URL record:
- **Purpose approved** — audience, intent and primary action are explicit.
- **Content implemented** — at least six useful sections; facts checked.
- **Technical SEO verified** — status, title, description, H1/H2, canonical, robots, sitemap and links.
- **Rendering verified** — raw HTML and browser-rendered output checked at desktop and mobile widths.
- **Independent re-audit passed** — the crawler sees the expected content and page identity.
- **Released** — only after the relevant preview checks and controlled release approval.

## Recommended implementation order

1. Route/HTML identity and canonical correctness across all URLs.
2. Rendered-content availability and indexability decisions.
3. Core conversion pages: homepage, pricing, feature pages, booking/contact.
4. High-intent comparison and alternatives pages.
5. Question-led answers and category education.
6. Industry pages and resources/growth tools.
7. Legal/help pages after operational and legal owners confirm the facts.
8. Full crawl, Search Console validation, and conversion measurement.

**No production edits are made by this architecture document.** It is the page-by-page specification against which implementation and verification will be tracked.


## Observed baseline from audit 61014b3a-37fa-4910-9c0b-f6104de94f92

The audit completed 50 URL fetches without JavaScript rendering. All 50 returned records; 43 were below 150 extracted words, 13 had zero extracted words and zero H1s, and the crawl reached its 50-page budget. These are crawler observations, not proof that every affected page is empty in a real browser.

- 29 URLs are explicitly served as static marketing HTML by `cloudflare/worker.ts` and the public asset tree (homepage, pricing, security, feature pages, answers, alternatives, comparisons and two resource articles).
- Other audited public URLs are routed through the React SPA surface (including booking, growth, resources hub, knowledge, contact, privacy, terms, cookies and industry pages); they need rendered-browser verification.
- `/signup` is routed to the app host and the audit recorded a 308 redirect to `https://app.avenize.com/signup`. Treat it as a conversion route, not a standalone indexable content page.
- The worker's static marketing route allowlist and the sitemap must stay synchronized. The sitemap currently includes all 50 discovered URLs, so the redirecting signup URL and any authenticated/non-public help route need explicit indexability decisions.
- `public/marketing/index.html` contains legacy “The Avenue for Business” wording. The current product positioning is “Your business, in clear view.” Confirm which homepage artifact is actually served before editing either copy source.

The next review pass must inspect the actual rendered HTML for all 50 URLs and record the 8 audit parameters above. Do not infer rendered failure from the non-JavaScript audit alone.
