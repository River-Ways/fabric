# Avenize Free Business Tools & Growth Engine

## Objective

Use genuinely useful business tools to attract business owners worldwide, capture high-intent registrations at the point of value, and turn each tool into a repeatable content, explainer-video, distribution and measurement package.

The public promise is usefulness first. Visitors can understand the tool and enter their information without an account. They must create an Avenize account before the completed result is revealed.

## Existing foundation discovered

The repository already contains:
- `/growth`: seven interactive tools — profit margin, break-even, ROI, cash runway, sales conversion, customer lifetime value and a five-question business health check.
- `/resources`: a searchable business-resource directory.
- Signup, email confirmation, OAuth, onboarding and a canonical post-auth destination flow.
- Attribution capture and existing funnel analytics foundations.

Do not rebuild these capabilities as a separate resource centre. Extend and connect the existing routes and systems.

## Anonymous access contract

1. Tool pages and explanations are public.
2. Visitors may enter their figures and complete one anonymous tool session.
3. The result is not rendered to an anonymous visitor.
4. At completion, the visitor is invited to create a free Avenize account.
5. The completed result is held for a short hand-off window and the user is returned to it after signup and email confirmation.
6. After authentication, users can continue using the free tools without the anonymous gate.
7. The signup prompt must clearly state that no payment is required to reveal the first result.

### Current implementation boundary

The first frontend slice stores only the formatted result (not the original input fields) in browser local storage for up to 30 minutes so the hand-off can survive an email-confirmation link opening a new tab. The anonymous-attempt marker is also browser-local.

This is a conversion gate, not a tamper-proof abuse-control system. A visitor can clear or modify browser storage, and the result hand-off is not yet persisted to the Avenize account. Do not describe it as server-enforced or certified. Before scaling paid acquisition, replace or reinforce the browser-local marker and result hand-off with a server-side, expiring session record, authenticated claim operation, abuse controls and audit events. Do not expose the result from a public API before the authenticated claim succeeds.

## First implementation slice

- Add a protected `/growth/result` route.
- Hide all seven anonymous results until signup.
- Preserve the formatted result for 30 minutes through the signup and email-confirmation flow.
- Carry the safe result destination through email confirmation and OAuth callbacks.
- Allow authenticated visitors to see tool results directly.
- Preserve the existing `/growth` and `/resources` surfaces.

## Growth Engine programme

### A. Free Business Tools
Prioritise the next tool releases based on search demand, business-owner intent, usefulness, build effort and Avenize product fit.

Candidate first acquisition packages:
1. Invoice Generator
2. Quotation Generator
3. Profit Margin Calculator
4. Product Pricing Calculator
5. Cash Flow Calculator
6. Break-even Calculator
7. Receipt Generator
8. WhatsApp Link and QR Generator
9. Social Caption Generator
10. Business Health Check
11. Startup Cost Calculator
12. Stock Reorder Calculator

Do not publish a tool until calculations, validation, localisation, privacy, accessibility and mobile behavior have been tested.

### B. Content & Media Studio
Every tool launch should have a proportionate package:
- Tool landing page and useful instructions.
- Short explainer and step-by-step demonstration video.
- Educational article with worked examples and FAQs.
- Social adaptations for relevant channels.
- Transcript, captions, accessible visual assets and internal links.
- Guest-post pitch or partner distribution where editorially relevant.

Avoid thin duplicate articles, fabricated claims, fake testimonials and spam backlinks.

### C. Growth Intelligence
Measure the full path:
- Discovery source and landing page.
- Tool start and completion.
- Signup CTA view and click.
- Signup started and completed.
- Email confirmation and authenticated result reveal.
- Meaningful workspace activation.
- Paid conversion and customer acquisition cost.

Keep analytics non-blocking and distinguish measured outcomes from assumptions.

## Ordered workstream register

| Priority | Workstream | Status | Closure evidence |
|---:|---|---|---|
| 1 | Reuse existing growth routes, tools, auth and attribution | Source-inspected | Existing routes and modules identified |
| 2 | Anonymous result gate and protected result hand-off | Implemented on feature branch; verification pending | Unit/E2E tests and signup/email/OAuth return-path checks |
| 3 | Server-side anonymous session, expiry and authenticated result claim | Not started | Migration, RLS/RPC or Edge Function review, abuse tests, production evidence |
| 4 | Tool input validation and calculation correctness | Partial / audit required | Formula fixtures, boundary tests and localisation checks |
| 5 | Resource Centre UX and tool-specific landing pages | Existing foundation; enhancement pending | Mobile/accessibility review and SEO route checks |
| 6 | First three flagship tools: invoice, quotation, product pricing | Not started | Functional acceptance tests and launch packages |
| 7 | Explainer-video production workflow and templates | Not started | Approved scripts, storyboard, demo QA and published videos |
| 8 | Editorial and social repurposing workflow | Not started | Approved content package and distribution log |
| 9 | Growth funnel attribution and reporting | Existing foundations; integration pending | Event dictionary, end-to-end attribution tests and conversion report |
| 10 | Independent validation and release certification | Not started | Independent test evidence and controlled release decision |

## Release rule

A code change is not a verified feature; a verified feature is not independently validated; and neither is a production release. Keep the status distinctions explicit. Do not promote the anonymous result gate as server-enforced until the backend session and claim controls are implemented and tested.
