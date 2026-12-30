# Avenize Application Route and Access Map — 2026-12-30

**Purpose:** Internal route inventory and authorization acceptance map. This is not a public search-engine sitemap.  
**Candidate PR:** [#1224](https://github.com/River-Ways/fabric/pull/1224), branch `fix/vercel-target-policy-20261230`, based on SEO candidate PR #1178. Draft and unmerged.  
**Source file:** `src/App.tsx`, candidate blob `fe97f791b3848d1ed08885553dbec59df6b835ca`  
**AST inventory generator:** `scripts/generate-route-access-inventory.mjs`, blob `ff37b798a33a9628ce531c959d727ef4b33cc952`  
**Scope:** React Router declarations and generated legacy redirects visible in App.tsx. Component-level guards, data/RPC authorization and deployed host behavior require separate verification.

## 1. Source inventory result

| Route construct | Count |
|---|---:|
| Root-level route declarations (includes the /app parent) | 44 |
| Nested /app child declarations (excluding index) | 138 |
| /app index route | 1 |
| Legacy flat-path redirects generated from appRoutes[] | 28 |
| **Candidate route definitions** | **211** |
| Unique non-index path patterns | 210 |
| Duplicate path groups | 0 (expected) |
| Conflicting path groups | 0 (expected) |

The earlier 139-route snapshot (74 module-gated, 53 member-guarded, 12 redirects) is not the current source count. PR #1224 removes six shadowing entries from the generated alias list and adds one explicit `/dashboard → /app` redirect. The candidate target is 183 static declarations (44 root-level including the /app parent, 138 nested children and one index) plus 28 generated aliases, for 211 definitions and 210 unique non-index path patterns. These are **candidate expected counts** until the exact-head AST check passes.

## 2. Critical interpretation rules

- `guarded()` in App.tsx wraps a `RouteErrorBoundary`; it is **not** an authentication or authorization guard.
- `mg(module, element)` wraps `RequireModule`, which uses the server-authoritative `can_access_module` contract. Verify that the RPC enforces both entitlement and readiness.
- Every nested `/app/*` child inherits the parent `/app` `RequireAuth` and Shell. That proves the parent authentication wrapper exists, not that every component's actions and data queries are role- and tenant-safe.
- `/builder`, `/platform-ops` and `/riverways-admin` require a session and have separate platform-admin backend gates. Platform administration must remain restricted to authorized River Ways personnel.
- Token routes such as `/sign/:token` and `/quote/:token` require explicit token-scoped authorization and must not be treated as ordinary anonymous data access.
- The app route map is internal. Do not publish authenticated, member, customer-token or River Ways administration paths in `sitemap.xml`.

## 3. Root-level route declarations

| Path | Component | Wrapper / route behavior | App.tsx line |
|---|---|---|---:|
| `/` | PaymentReturnLanding | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 395 |
| `/growth` | GrowthTools | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 396 |
| `/answers` | PublicAnswers | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 397 |
| `/answers/:slug` | PublicAnswers | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 398 |
| `/compare` | PublicCompare | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 399 |
| `/compare/:slug` | PublicCompare | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 400 |
| `/resources` | GrowthResources | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 401 |
| `/industry/:slug` | IndustryPage | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 402 |
| `/v1` | — | Redirect → / | 408 |
| `/dashboard` | — | Redirect → /app (one hop) | 411 |
| `/chat` | — | Redirect → /app/chat | 412 |
| `/crm` | — | Redirect → /app/crm | 413 |
| `/tasks` | — | Redirect → /app/tasks | 414 |
| `/settings` | — | Redirect → /app/settings | 415 |
| `/settings/*` | — | Redirect → /app/settings | 416 |
| `/login` | Login | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 417 |
| `/signup` | Signup | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 418 |
| `/forgot-password` | ForgotPassword | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 419 |
| `/update-password` | UpdatePassword | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 420 |
| `/onboarding` | Onboarding | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 421 |
| `/join/:inviteId` | Join | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 422 |
| `/pricing` | Pricing | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 423 |
| `/auth/callback` | AuthCallback | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 424 |
| `/upgrade` | Premium | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 425 |
| `/owner-insights` | OwnerInsights | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 426 |
| `/field-location` | FieldLocation | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 427 |
| `/lead/:source?` | LeadCapture | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 428 |
| `/leads` | LeadCapture | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 429 |
| `/book` | PublicAppointments | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 430 |
| `/book/:slug` | PublicAppointments | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 431 |
| `/sign/:token` | SignDocument | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 432 |
| `/quote/:token` | QuotePortal | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 434 |
| `/builder` | BuilderDashboard | RequireAuth + platform-admin backend allowlist | 438 |
| `/platform-ops` | PlatformOpsDashboard | RequireAuth + platform-admin backend allowlist | 443 |
| `/riverways-admin` | RiverwaysAdmin | RequireAuth + platform-admin backend allowlist | 446 |
| `/avenize/governance` | — | Redirect → /riverways-admin?section=governance | 452 |
| `/knowledge` | HelpCenter | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 457 |
| `/privacy` | Privacy | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 458 |
| `/terms` | Terms | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 459 |
| `/contact` | Contact | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 460 |
| `/cookies` | CookiePolicy | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 461 |
| `/settings/profile` | — | Redirect → /app/settings/profile | 466 |
| `*` | NotFound | guarded() error boundary only or component/token-specific authorization; inspect component and server RPC | 467 |
| `/app` | — | RequireAuth + Shell | 469 |

## 4. Authenticated application child routes

| Path | Component | Wrapper / route behavior | App.tsx line |
|---|---|---|---:|
| `/app` | BusinessHome | Inherits /app RequireAuth | 476 |
| `/app/community` | CompanyHome | Inherits /app RequireAuth; component-level role/data authorization still to verify | 478 |
| `/app/crm` | CRM | Module gate: crm (RequireModule / can_access_module) | 479 |
| `/app/leads` | Leads | Module gate: crm (RequireModule / can_access_module) | 480 |
| `/app/requests` | Requests | Module gate: crm (RequireModule / can_access_module) | 481 |
| `/app/orders` | SalesOrders | Module gate: crm (RequireModule / can_access_module) | 482 |
| `/app/projects/templates` | ProjectTemplates | Module gate: projects (RequireModule / can_access_module) | 483 |
| `/app/projects` | ProjectsNigeria | Module gate: projects (RequireModule / can_access_module) | 484 |
| `/app/finance` | FinanceCenter | Module gate: finance (RequireModule / can_access_module) | 485 |
| `/app/quotes` | Quotes | Module gate: crm (RequireModule / can_access_module) | 486 |
| `/app/payments` | Payments | Module gate: finance (RequireModule / can_access_module) | 487 |
| `/app/hr` | HumanResources | Module gate: hr (RequireModule / can_access_module) | 488 |
| `/app/people` | People | Module gate: hr (RequireModule / can_access_module) | 489 |
| `/app/dashboard` | — | Redirect → /app | 492 |
| `/app/profile` | — | Redirect → /app/settings/profile | 493 |
| `/app/staff` | — | Redirect → /app/people | 494 |
| `/app/awards` | — | Redirect → /app/wall?tab=recognition | 495 |
| `/app/kudos` | — | Redirect → /app/wall?tab=recognition | 496 |
| `/app/polls` | — | Redirect → /app/wall?tab=polls | 497 |
| `/app/finance/invoices` | — | Redirect → /app/finance | 499 |
| `/app/settings/subscription` | — | Redirect → /app/subscription | 500 |
| `/app/recruitment` | Recruitment | Module gate: hr (RequireModule / can_access_module) | 501 |
| `/app/appraisals` | Appraisals | Module gate: hr (RequireModule / can_access_module) | 502 |
| `/app/payroll` | Payroll | Module gate: finance (RequireModule / can_access_module) | 503 |
| `/app/operations` | Operations | Module gate: projects (RequireModule / can_access_module) | 504 |
| `/app/sales-performance` | SalesPerformance | Module gate: crm (RequireModule / can_access_module) | 505 |
| `/app/logistics` | Logistics | Module gate: inventory (RequireModule / can_access_module) | 506 |
| `/app/equipment` | Equipment | Module gate: inventory (RequireModule / can_access_module) | 507 |
| `/app/lab` | LabQC | Module gate: inventory (RequireModule / can_access_module) | 508 |
| `/app/inventory` | InventoryNigeria | Module gate: inventory (RequireModule / can_access_module) | 509 |
| `/app/reports` | Reports | Module gate: reports (RequireModule / can_access_module) | 510 |
| `/app/settings` | Settings | Inherits /app RequireAuth; component-level role/data authorization still to verify | 511 |
| `/app/settings/projects` | ProjectSettings | Inherits /app RequireAuth; component-level role/data authorization still to verify | 512 |
| `/app/settings/roles` | RoleSettings | Inherits /app RequireAuth; component-level role/data authorization still to verify | 513 |
| `/app/settings/profile` | Profile | Inherits /app RequireAuth; component-level role/data authorization still to verify | 514 |
| `/app/settings/workspace` | WorkspaceSettings | Inherits /app RequireAuth; component-level role/data authorization still to verify | 515 |
| `/app/settings/payments` | PaymentSettings | Inherits /app RequireAuth; component-level role/data authorization still to verify | 516 |
| `/app/settings/webhooks` | Webhooks | Inherits /app RequireAuth; component-level role/data authorization still to verify | 517 |
| `/app/settings/api-keys` | APIKeys | Module gate: api (RequireModule / can_access_module) | 518 |
| `/app/properties` | Properties | Module gate: crm (RequireModule / can_access_module) | 519 |
| `/app/property-owners` | PropertyOwners | Module gate: crm (RequireModule / can_access_module) | 520 |
| `/app/property-sales` | PropertySales | Module gate: crm (RequireModule / can_access_module) | 521 |
| `/app/leases` | LeaseManagement | Module gate: crm (RequireModule / can_access_module) | 522 |
| `/app/maintenance` | MaintenanceRequests | Module gate: inventory (RequireModule / can_access_module) | 523 |
| `/app/signatures` | ElectronicSignatures | Module gate: legal (RequireModule / can_access_module) | 524 |
| `/app/documents` | DocumentsHub | Module gate: knowledge (RequireModule / can_access_module) | 525 |
| `/app/budgets` | Budgets | Module gate: finance (RequireModule / can_access_module) | 526 |
| `/app/subscription` | Subscription | Inherits /app RequireAuth; component-level role/data authorization still to verify | 527 |
| `/app/premium` | Premium | Inherits /app RequireAuth; component-level role/data authorization still to verify | 528 |
| `/app/staff/:staffId` | StaffProfile | Module gate: hr (RequireModule / can_access_module) | 529 |
| `/app/infrastructure` | BusinessInfrastructure | Module gate: inventory (RequireModule / can_access_module) | 530 |
| `/app/home` | Dashboard | Inherits /app RequireAuth; component-level role/data authorization still to verify | 531 |
| `/app/capture` | — | Redirect → /app/meetings | 532 |
| `/app/ask` | AskAvenize | Inherits /app RequireAuth; component-level role/data authorization still to verify | 533 |
| `/app/observer` | ObserverView | Inherits /app RequireAuth; component-level role/data authorization still to verify | 534 |
| `/app/activity` | ObserverView | Inherits /app RequireAuth; component-level role/data authorization still to verify | 535 |
| `/app/simulation` | Simulation | Module gate: intelligence (RequireModule / can_access_module) | 536 |
| `/app/scenarios` | Simulation | Module gate: intelligence (RequireModule / can_access_module) | 537 |
| `/app/intelligence` | IntelligenceHub | Module gate: intelligence (RequireModule / can_access_module) | 538 |
| `/app/intelligence/desks` | OperationalIntelligenceDesks | Module gate: intelligence (RequireModule / can_access_module) | 539 |
| `/app/governance` | GovernanceHub | Module gate: self_audit (RequireModule / can_access_module) | 540 |
| `/app/migration` | MigrationPipeline | Module gate: inventory (RequireModule / can_access_module) | 541 |
| `/app/vendor-portal` | VendorPortal | Module gate: procurement (RequireModule / can_access_module) | 542 |
| `/app/control` | ControlAuditHub | Module gate: self_audit (RequireModule / can_access_module) | 543 |
| `/app/personas` | PersonaHub | Module gate: hr (RequireModule / can_access_module) | 544 |
| `/app/cockpit` | ExecutiveCockpit | Module gate: cockpit (RequireModule / can_access_module) | 545 |
| `/app/executive` | ExecutiveCockpit | Module gate: cockpit (RequireModule / can_access_module) | 546 |
| `/app/wall` | CompanyWall | Module gate: wall (RequireModule / can_access_module) | 547 |
| `/app/market` | MarketIndex | Module gate: market (RequireModule / can_access_module) | 548 |
| `/app/legal` | Legal | Module gate: legal (RequireModule / can_access_module) | 549 |
| `/app/procurement` | Procurement | Module gate: procurement (RequireModule / can_access_module) | 550 |
| `/app/rfqs` | Procurement | Module gate: procurement (RequireModule / can_access_module) | 551 |
| `/app/memory` | OrganizationalMemory | Module gate: memory (RequireModule / can_access_module) | 552 |
| `/app/reality-gap` | RealityGap | Module gate: reality_gap (RequireModule / can_access_module) | 553 |
| `/app/self-audit` | SelfAudit | Module gate: self_audit (RequireModule / can_access_module) | 554 |
| `/app/data-quality` | DataQuality | Module gate: self_audit (RequireModule / can_access_module) | 555 |
| `/app/okrs` | OKR | Module gate: hr (RequireModule / can_access_module) | 556 |
| `/app/risks` | RiskRegister | Module gate: self_audit (RequireModule / can_access_module) | 557 |
| `/app/trust` | TrustRecovery | Module gate: self_audit (RequireModule / can_access_module) | 558 |
| `/app/owner-intelligence` | OwnerIntelligence | Module gate: self_audit (RequireModule / can_access_module) | 559 |
| `/app/discovery` | DiscoveryIntelligence | Module gate: discovery (RequireModule / can_access_module) | 560 |
| `/app/growth-center` | GrowthCommandCenter | Inherits /app RequireAuth; component-level role/data authorization still to verify | 561 |
| `/app/growth-engine` | OrganicGrowthEngine | Inherits /app RequireAuth; component-level role/data authorization still to verify | 562 |
| `/app/review` | MonthlyReview | Module gate: self_audit (RequireModule / can_access_module) | 563 |
| `/app/more` | More | Inherits /app RequireAuth; component-level role/data authorization still to verify | 564 |
| `/app/social` | Social | Module gate: crm (RequireModule / can_access_module) | 565 |
| `/app/approvals` | Approvals | Module gate: approvals (RequireModule / can_access_module) | 566 |
| `/app/tasks` | Tasks | Module gate: tasks (RequireModule / can_access_module) | 567 |
| `/app/merit` | Merit | Module gate: hr (RequireModule / can_access_module) | 568 |
| `/app/cashflow` | CashFlow | Module gate: finance (RequireModule / can_access_module) | 569 |
| `/app/chat` | Chat | Module gate: chat (RequireModule / can_access_module) | 570 |
| `/app/knowledge` | Knowledge | Module gate: knowledge (RequireModule / can_access_module) | 571 |
| `/app/automations` | Automations | Module gate: automations (RequireModule / can_access_module) | 572 |
| `/app/tickets` | Tickets | Module gate: tasks (RequireModule / can_access_module) | 573 |
| `/app/campaigns` | Campaigns | Module gate: crm (RequireModule / can_access_module) | 574 |
| `/app/accounting` | Accounting | Module gate: finance (RequireModule / can_access_module) | 575 |
| `/app/branding` | BrandingSettings | Inherits /app RequireAuth; component-level role/data authorization still to verify | 576 |
| `/app/security` | SecuritySettings | Module gate: security (RequireModule / can_access_module) | 577 |
| `/app/sso` | SSOSettings | Module gate: sso (RequireModule / can_access_module) | 578 |
| `/app/live-chat` | LiveChat | Module gate: chat (RequireModule / can_access_module) | 579 |
| `/app/invoices` | FinanceNigeria | Module gate: finance (RequireModule / can_access_module) | 580 |
| `/app/e-invoicing` | — | Redirect → /app/finance | 581 |
| `/app/api` | APISettings | Module gate: api (RequireModule / can_access_module) | 582 |
| `/app/portal` | CustomerPortal | Inherits /app RequireAuth; component-level role/data authorization still to verify | 583 |
| `/app/calendar` | Calendar | Inherits /app RequireAuth; component-level role/data authorization still to verify | 584 |
| `/app/requisitions` | Requisitions | Inherits /app RequireAuth; component-level role/data authorization still to verify | 585 |
| `/app/time` | TimeTracking | Inherits /app RequireAuth; component-level role/data authorization still to verify | 586 |
| `/app/events` | Events | Inherits /app RequireAuth; component-level role/data authorization still to verify | 587 |
| `/app/monitoring` | Monitoring | Inherits /app RequireAuth; component-level role/data authorization still to verify | 588 |
| `/app/organogram` | Organogram | Inherits /app RequireAuth; component-level role/data authorization still to verify | 589 |
| `/app/departments` | Departments | Inherits /app RequireAuth; component-level role/data authorization still to verify | 590 |
| `/app/meetings` | Meetings | Inherits /app RequireAuth; component-level role/data authorization still to verify | 591 |
| `/app/meeting-capture` | MeetingCapture | Inherits /app RequireAuth; component-level role/data authorization still to verify | 592 |
| `/app/meetings/:meetingId/intelligence` | MeetingIntelligenceView | Inherits /app RequireAuth; component-level role/data authorization still to verify | 593 |
| `/app/meetings/:meetingId/report` | MeetingReportView | Inherits /app RequireAuth; component-level role/data authorization still to verify | 594 |
| `/app/meeting-analytics` | MeetingAnalyticsView | Inherits /app RequireAuth; component-level role/data authorization still to verify | 595 |
| `/app/meetings-new` | — | Redirect → /app/meetings | 596 |
| `/app/notifications` | Notifications | Inherits /app RequireAuth; component-level role/data authorization still to verify | 597 |
| `/app/admin-analytics` | AdminAnalytics | Inherits /app RequireAuth; component-level role/data authorization still to verify | 598 |
| `/app/audit-log` | AuditLog | Inherits /app RequireAuth; component-level role/data authorization still to verify | 599 |
| `/app/export` | DataExport | Inherits /app RequireAuth; component-level role/data authorization still to verify | 600 |
| `/app/search` | SearchPage | Inherits /app RequireAuth; component-level role/data authorization still to verify | 601 |
| `/app/comments` | CommentsPage | Inherits /app RequireAuth; component-level role/data authorization still to verify | 602 |
| `/app/currency` | CurrencyExchange | Inherits /app RequireAuth; component-level role/data authorization still to verify | 603 |
| `/app/workflows` | WorkflowBuilder | Inherits /app RequireAuth; component-level role/data authorization still to verify | 604 |
| `/app/organization` | Organization | Inherits /app RequireAuth; component-level role/data authorization still to verify | 605 |
| `/app/subsidiaries` | Subsidiaries | Inherits /app RequireAuth; component-level role/data authorization still to verify | 606 |
| `/app/board` | — | Redirect → /app/organization?tab=governance | 609 |
| `/app/leave` | LeaveManagement | Inherits /app RequireAuth; component-level role/data authorization still to verify | 610 |
| `/app/announcements` | Announcements | Inherits /app RequireAuth; component-level role/data authorization still to verify | 611 |
| `/app/expenses` | ExpenseClaims | Inherits /app RequireAuth; component-level role/data authorization still to verify | 612 |
| `/app/receipts` | Receipts | Inherits /app RequireAuth; component-level role/data authorization still to verify | 613 |
| `/app/assets` | AssetManagement | Inherits /app RequireAuth; component-level role/data authorization still to verify | 614 |
| `/app/booking` | ResourceBooking | Inherits /app RequireAuth; component-level role/data authorization still to verify | 615 |
| `/app/services` | Services | Inherits /app RequireAuth; component-level role/data authorization still to verify | 616 |
| `/app/purchase-orders` | PurchaseOrders | Inherits /app RequireAuth; component-level role/data authorization still to verify | 617 |
| `/app/vendors` | Vendors | Inherits /app RequireAuth; component-level role/data authorization still to verify | 618 |
| `/app/attendance` | Attendance | Inherits /app RequireAuth; component-level role/data authorization still to verify | 619 |
| `/app/notifications-center` | NotificationsCenter | Inherits /app RequireAuth; component-level role/data authorization still to verify | 620 |

## 5. Generated legacy flat-path redirects

These 28 aliases are generated from `appRoutes[]` and redirect to `/app/:module`. They are not separate page components.

| Legacy path | Destination |
|---|---|
| `/projects` | `/app/projects` |
| `/finance` | `/app/finance` |
| `/quotes` | `/app/quotes` |
| `/payments` | `/app/payments` |
| `/hr` | `/app/hr` |
| `/inventory` | `/app/inventory` |
| `/reports` | `/app/reports` |
| `/more` | `/app/more` |
| `/social` | `/app/social` |
| `/approvals` | `/app/approvals` |
| `/merit` | `/app/merit` |
| `/cashflow` | `/app/cashflow` |
| `/automations` | `/app/automations` |
| `/tickets` | `/app/tickets` |
| `/campaigns` | `/app/campaigns` |
| `/accounting` | `/app/accounting` |
| `/branding` | `/app/branding` |
| `/security` | `/app/security` |
| `/sso` | `/app/sso` |
| `/api` | `/app/api` |
| `/portal` | `/app/portal` |
| `/calendar` | `/app/calendar` |
| `/requisitions` | `/app/requisitions` |
| `/time` | `/app/time` |
| `/events` | `/app/events` |
| `/monitoring` | `/app/monitoring` |
| `/organogram` | `/app/organogram` |
| `/meetings` | `/app/meetings` |

The following paths are explicit declarations, not generated aliases: `/dashboard → /app`, `/chat → /app/chat`, `/crm → /app/crm`, `/tasks → /app/tasks` and `/settings → /app/settings`. `/knowledge` remains the public Help Center; the authenticated Knowledge module is `/app/knowledge`.

## 6. Route-map gaps to close

1. **AST-backed inventory:** implemented in draft PR #1224 with `scripts/generate-route-access-inventory.mjs`, exact-count tests and CI `avenize:routes:check`; the machine-readable JSON artifact is generated during CI. Exact-head CI and artifact verification remain pending.
2. **Component authorization:** inspect each route component for active membership, role, ownership and action-level authorization. Do not infer security from `guarded()`.
3. **Server authorization:** map each data query, RPC, Edge Function and mutation to its server-side authorization contract and negative tests.
4. **Entitlement map:** map each module-gated route to its canonical module key, plan entitlement, readiness flag and server enforcement.
5. **Platform-admin boundary:** test customer owner/member and anonymous attempts against every River Ways admin route and underlying RPC.
6. **Token boundary:** test valid, expired, revoked, wrong-tenant and cross-signer/cross-customer tokens for signing, quote and portal routes.
7. **Direct URL coverage:** test each route by direct navigation for anonymous, active member, inactive member, wrong business, wrong role and unentitled plan as applicable.
8. **Navigation parity:** compare route map with sidebar, command palette, in-app links and legacy redirects; identify orphaned, duplicate and unreachable pages.
9. **State quality:** verify loading, empty, error, forbidden, module-not-ready, upgrade-needed and not-found states.
10. **Deployment parity:** verify SPA rewrites, marketing/app host split, canonical metadata, route HTTP responses and redirects in the exact Vercel Preview.

## 7. Known integration discrepancy to inspect

The SEO candidate PR #1178 removes generic `/book` from the public sitemap and redirects the unscoped route to `/contact`, retaining business-specific `/book/:slug`. Draft PR #1224 adds the equivalent Vercel redirects and a live Preview assertion; the Cloudflare Worker already applies the same edge redirect. App.tsx still declares `/book` as `PublicAppointments`, so local/dev or a misconfigured edge could expose the generic route. Confirm the Preview and decide whether the source route should be removed before release.

## 8. Closure criteria

- Generated route inventory matches the actual runtime router after normalization.
- Every route has an owner, purpose, access class, entitlement/role rule, data boundary and test reference.
- No route is accessible merely because it is hidden from navigation.
- Every protected route and mutation passes positive and negative server-side tests.
- Platform-admin access remains River Ways-only.
- Public marketing sitemap and internal application route map are separate and consistent with actual host routing.
- Exact-head CI, browser tests and independent authorization review pass.

**Status:** Candidate AST inventory and route-collision correction are IMPLEMENTED in draft PR #1224; exact-head CI and generated JSON artifact are pending. Component/server authorization audit, browser matrix and independent validation remain OPEN. No production change was made.


## 9. 2026-12-30 route-collision correction integrated into candidate PR #1224

The route correction from draft PR #1223 has been copied into the Vercel/SEO integration candidate [PR #1224](https://github.com/River-Ways/fabric/pull/1224), based on the SEO branch rather than the older integration snapshot:

- Remove six entries from the generated `appRoutes[]` legacy alias list: `dashboard`, `crm`, `tasks`, `chat`, `settings` and `knowledge`.
- Preserve explicit root redirects for `/chat`, `/crm`, `/tasks` and `/settings`.
- Add an explicit one-hop `/dashboard → /app` redirect instead of `/dashboard → /app/dashboard → /app`.
- Preserve `/knowledge` as the Help Center route. The app Knowledge module remains at `/app/knowledge`; it must not be shadowed by a generated flat alias.
- Add an AST-backed TypeScript/JSX inventory generator, route-contract tests, CI check and downloadable JSON artifact.

The candidate target is 183 static declarations (44 root-level including the /app parent, 138 nested children and one index route), 28 generated legacy aliases, 211 route definitions and 210 unique non-index path patterns. The checker also guards duplicate/conflicting paths, /app authentication inheritance, the River Ways platform-admin boundary and the public-sitemap/app-route boundary.

**Important:** these are expected candidate counts, not yet a verified run result. PR #1224 remains draft and unmerged; exact-head CI and its generated inventory artifact must pass before this map is certified as the integrated source of truth.


## 10. Machine-readable route inventory and CI contract

- Generate locally with `npm run avenize:routes:inventory`; verify counts and boundaries with `npm run avenize:routes:check`.
- PR #1224's CI `ui-contract` job runs both commands and uploads `avenize-app-route-inventory-[run id]` for 14 days. The JSON includes normalized route path, route kind, source line, component, wrapper/access signals and source hash.
- The AST-generated JSON is the authoritative machine-readable inventory for exact line numbers. The line references in the Markdown tables are the prior manual snapshot and should not be used for source navigation after the route correction; refresh them from the generated artifact when the first exact-head run completes.
- Public `public/sitemap.xml` remains separate and contains only canonical public marketing URLs. Authenticated `/app/*`, platform administration and token routes must never be added to it.
