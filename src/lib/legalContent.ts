/**
 * Legal document content.
 *
 * All public legal documents are declared as structured content and rendered by
 * one component (`LegalDocumentPage`). Fifteen near-identical page components
 * would be fifteen places for the version header, the counsel notice and the
 * section styling to drift apart — the exact "competing implementations"
 * problem the constitution forbids.
 *
 * Every factual claim here was checked against the codebase:
 *   - hosting      → wrangler.jsonc (Cloudflare Workers, avenize.com)
 *   - database     → Supabase Postgres with row-level security
 *   - payments     → Paddle (USD rail) and Paystack (NGN rail), server-verified
 *   - email        → Resend
 *   - analytics    → Google Analytics 4, consent-gated
 *   - monitoring   → Sentry, only when configured
 *   - AI           → provider optional; deterministic intelligence needs none
 * Nothing is asserted that the repository does not demonstrate.
 */

export type LegalBlock =
  | { kind: 'p'; text: string }
  | { kind: 'ul'; items: string[] }
  | { kind: 'table'; caption?: string; columns: string[]; rows: string[][] }
  | { kind: 'links'; items: Array<{ label: string; to: string }> }

export interface LegalSectionContent {
  title: string
  blocks: LegalBlock[]
}

export interface LegalContent {
  sections: LegalSectionContent[]
}

const p = (text: string): LegalBlock => ({ kind: 'p', text })
const ul = (items: string[]): LegalBlock => ({ kind: 'ul', items })
const links = (items: Array<{ label: string; to: string }>): LegalBlock => ({ kind: 'links', items })
const table = (columns: string[], rows: string[][], caption?: string): LegalBlock =>
  ({ kind: 'table', columns, rows, caption })

export const LEGAL_CONTENT: Record<string, LegalContent> = {
  '/legal/privacy': {
    sections: [
      {
        title: 'Scope',
        blocks: [
          p('This policy explains what personal data Avenize collects, why it is collected, where it is stored, who processes it, how long it is kept and how you can get it back or have it removed.'),
          p('Avenize is business software. Two kinds of people appear in it: the people who use it (account holders and their colleagues) and the people whose details those users enter (their own customers, contacts and employees). This policy covers both, and explains the difference in the sections below.'),
        ],
      },
      {
        title: 'Data we collect directly',
        blocks: [
          table(
            ['Category', 'Examples', 'Why'],
            [
              ['Account', 'Name, work email, password hash, profile details you provide', 'To create and secure your account and identify you to your colleagues'],
              ['Business', 'Business name, industry, currency, branding, settings', 'To operate the workspace you configure'],
              ['Billing', 'Plan, billing cycle, payment reference, invoice history', 'To provide the service you paid for and to meet accounting obligations'],
              ['Usage', 'Which modules were opened, when, and by which staff account', 'To operate the product, apply plan limits and understand where features fail'],
              ['Device and log', 'IP address, user agent, timestamps, error records', 'Security, abuse prevention and diagnosing faults'],
            ],
            'Categories of personal data collected'
          ),
        ],
      },
      {
        title: 'Data you enter about other people',
        blocks: [
          p('You can record your own customers, leads, suppliers and employees in Avenize. That data belongs to your business, and your business decides what to put in it. Avenize processes it on your instructions — we do not use it for our own purposes, and we do not sell it.'),
          p('If you enter information about another person, you are responsible for having a lawful basis to do so and for telling them how your business uses it. Avenize provides the tooling; your business is the controller of that data.'),
        ],
      },
      {
        title: 'Cookies and analytics',
        blocks: [
          p('Essential cookies keep you signed in and cannot be switched off. Functional, analytics, marketing and personalized-advertising cookies are all off until you allow them, and you can change or withdraw that choice at any time from the cookie settings.'),
          p('Analytics events are not sent at all until analytics consent is granted — Avenize does not merely store them less, it does not emit them.'),
          links([{ label: 'Cookie policy', to: '/legal/cookies' }]),
        ],
      },
      {
        title: 'AI features',
        blocks: [
          p('Where an AI-assisted feature is used, the content you submit to it is processed to produce the result. Avenize does not use your data to train models. The AI transparency page sets out exactly which surfaces use AI, what each receives and what stays human-reviewed.'),
          p('Avenize\'s core intelligence — health scores, recommendations, diagnoses, forecasts — is computed by database queries over your own records and involves no AI provider.'),
        ],
      },
      {
        title: 'Who processes data on our behalf',
        blocks: [
          p('Avenize uses a small number of infrastructure providers. Each one, and what it handles, is documented in the subprocessors list. Providers are bound to process data only on our instructions.'),
          links([{ label: 'Subprocessors', to: '/legal/subprocessors' }]),
        ],
      },
      {
        title: 'Where data is stored and transferred',
        blocks: [
          p('Data is stored in a managed Postgres platform and served through a global edge network. Depending on your location and the provider\'s infrastructure, data may be processed outside your country. Where a transfer leaves a jurisdiction with data-protection legislation, it relies on the provider\'s contractual transfer mechanisms. The specific locations are named on the data storage page.'),
        ],
      },
      {
        title: 'How long we keep data',
        blocks: [
          p('Retention differs by category. Business data is kept while your account is active. Billing records are kept longer because accounting and tax rules require it. The retention page gives the schedule and explains what survives cancellation and why.'),
        ],
      },
      {
        title: 'Your rights',
        blocks: [
          p('Subject to the law that applies to you, you can ask to see the personal data we hold about you, correct it, delete it, receive a copy in a portable format, restrict or object to certain processing, and withdraw consent for optional processing. Withdrawing consent for analytics stops those events immediately.'),
          p('Because business data belongs to your business, requests about records your employer entered are normally handled by that business as controller. Avenize will assist them.'),
        ],
      },
      {
        title: 'Security',
        blocks: [
          p('Access to business records is enforced in the database with row-level security, not by trusting the browser. Traffic is encrypted in transit and data is encrypted at rest by the storage platform. Provider secrets never reach the browser. The security page describes these controls without overstating them.'),
        ],
      },
      {
        title: 'Changes to this policy',
        blocks: [
          p('Each version carries a version number and an effective date, and material changes are recorded in the change history shown at the foot of this page. Continuing to use Avenize after a change takes effect means you accept the updated policy.'),
        ],
      },
      {
        title: 'Contact',
        blocks: [
          p('Privacy questions and rights requests go through our contact form. If you are in a jurisdiction whose regulator you can approach directly, you may also complain to that authority.'),
          links([{ label: 'Contact us', to: '/contact' }]),
        ],
      },
    ],
  },

  '/legal/terms': {
    sections: [
      {
        title: 'The agreement',
        blocks: [
          p('These terms govern your use of Avenize. By creating an account or using the service you agree to them on behalf of yourself and, where you are acting for a business, that business.'),
        ],
      },
      {
        title: 'Accounts and authorised users',
        blocks: [
          p('An account is held by a business. The person who creates it is responsible for the business\'s use of Avenize, for inviting colleagues, for the roles those colleagues hold and for keeping credentials secure. You must be legally able to enter this agreement and must give accurate information.'),
          p('Each user is responsible for activity under their own credentials. Tell us promptly if you believe an account has been compromised.'),
        ],
      },
      {
        title: 'Your content and your data',
        blocks: [
          p('You keep ownership of everything you put into Avenize — your business records, your customers\' details, your documents. We claim no ownership over it and we do not sell it.'),
          p('You grant us only the licence needed to operate the service: to store, process, back up and display your content to the users you authorise. You are responsible for having the right to enter the data you enter, including data about other people.'),
        ],
      },
      {
        title: 'Our intellectual property',
        blocks: [
          p('Avenize, its software, its design and its documentation remain ours. These terms grant you a right to use the service, not ownership of it. You may not copy, resell or reverse-engineer the service except where the law says you may.'),
        ],
      },
      {
        title: 'Acceptable use',
        blocks: [
          p('The acceptable use policy forms part of these terms and sets out what you may not do with Avenize, including unlawful activity, fraud, abuse, attempts to circumvent security or access another business\'s data, and misuse of the AI features.'),
        ],
      },
      {
        title: 'Third-party services',
        blocks: [
          p('Avenize relies on third-party infrastructure for hosting, storage, payments, email and optional AI processing. Those providers are listed in the subprocessors list. Their own terms apply to their part of the service, and we are not responsible for services we do not control.'),
          links([{ label: 'Subprocessors', to: '/legal/subprocessors' }]),
        ],
      },
      {
        title: 'AI features',
        blocks: [
          p('AI-assisted output is generated by software and can be wrong. It is provided to help you work, not as professional advice, and consequential actions are routed through human confirmation. You remain responsible for decisions you take using it. The AI transparency page explains where AI is used and what data it receives.'),
        ],
      },
      {
        title: 'Subscriptions, billing and taxes',
        blocks: [
          p('Avenize is sold on a subscription. Plans, billing cycles and prices are shown at the point of purchase, and the price you are charged is determined by the server, never by the browser. Where taxes apply to your purchase they are added or accounted for as required by the payment provider and local law.'),
          p('Prices are stated in the currency shown at checkout. Where more than one payment provider is offered, the currency determines which one handles the transaction.'),
        ],
      },
      {
        title: 'Renewal',
        blocks: [
          p('Subscriptions renew automatically for the same period unless cancelled before the renewal date. If a subscription was taken at a promotional or founding price, that price is held for that subscription on renewal as described at the time of purchase.'),
        ],
      },
      {
        title: 'Cancellation, refunds and failed payments',
        blocks: [
          p('You can cancel at any time; access continues to the end of the period you have paid for and then stops. The cancellation and refunds pages set out the detail, including what happens to your data afterwards.'),
          p('If a payment fails, we may retry it and may suspend access until it succeeds. We will not delete your data because a payment failed.'),
        ],
      },
      {
        title: 'Suspension and termination',
        blocks: [
          p('We may suspend or end access if these terms are broken, if the service is used to harm others, if we are required to by law, or if payment is not made. Where it is reasonable to do so we will tell you first and give you the opportunity to put things right.'),
          p('You may export your data before your account closes, and the data export page explains how.'),
        ],
      },
      {
        title: 'Availability',
        blocks: [
          p('We work to keep Avenize available and to fix faults promptly, but we do not promise uninterrupted service. Maintenance, provider outages and circumstances outside our control can interrupt it.'),
        ],
      },
      {
        title: 'Disclaimers and liability',
        blocks: [
          p('Avenize is provided as a business tool. We do not warrant that its output is accurate or complete for any particular purpose, and figures you rely on should be verified against your own records. Nothing in these terms excludes liability that cannot lawfully be excluded, including for fraud or death or personal injury caused by negligence.'),
        ],
      },
      {
        title: 'Governing law and disputes',
        blocks: [
          p('The governing law and the forum for disputes depend on where you contract with us and are being finalised as part of launch. This clause is flagged for qualified legal review before it is relied upon; until then, please raise any dispute with us directly through our contact form first.'),
          links([{ label: 'Contact us', to: '/contact' }]),
        ],
      },
      {
        title: 'Changes to these terms',
        blocks: [
          p('We may update these terms as the service changes. Each version carries a number and effective date and is recorded in the change history. Material changes will be communicated before they take effect.'),
        ],
      },
    ],
  },

  '/legal/cookies': {
    sections: [
      {
        title: 'How consent works here',
        blocks: [
          p('Avenize asks for consent before setting anything optional, and records your decision with the version of the categories you agreed to. Consent is not permanent: you can change or withdraw it at any time, and withdrawing it takes effect immediately.'),
          p('There are four categories. Essential is required and cannot be switched off. Functional, analytics, marketing and personalized advertising are separate choices — allowing marketing does not imply permission to personalise advertising.'),
        ],
      },
      {
        title: 'What is actually used',
        blocks: [
          table(
            ['Category', 'Provider', 'Purpose', 'Control'],
            [
              ['Essential', 'Avenize', 'Keeps you signed in and secures your session', 'Always on'],
              ['Functional', 'Avenize', 'Remembers preferences such as theme and your last workspace', 'Consent'],
              ['Analytics', 'Google Analytics 4', 'Aggregate product usage and campaign measurement', 'Consent'],
              ['Marketing', 'Google Analytics 4', 'Measures which campaigns brought people to Avenize', 'Consent'],
              ['Personalized advertising', 'None currently active', 'Would allow ad providers to personalise advertising', 'Consent'],
            ],
            'Technologies used by Avenize'
          ),
        ],
      },
      {
        title: 'What we do not use',
        blocks: [
          p('Avenize does not currently load advertising pixels, session-recording tools or cross-site tracking networks. No personalized-advertising provider is active. This page is kept aligned with the codebase — a technology is only listed once it is actually in use.'),
        ],
      },
      {
        title: 'Analytics before consent',
        blocks: [
          p('Google\'s consent mode defaults to denied for storage and advertising signals, and Avenize additionally suppresses the events themselves until analytics consent is granted. An unconsented visitor therefore produces no analytics payload at all.'),
        ],
      },
      {
        title: 'How to control cookies',
        blocks: [
          p('Use the cookie preferences panel to change your choices, or your browser settings to block or delete cookies. Blocking essential cookies will prevent sign-in from working.'),
        ],
      },
    ],
  },

  '/legal/ai-transparency': {
    sections: [
      {
        title: 'You are always talking to software',
        blocks: [
          p('Sarah, Avenize\'s assistant, is an AI system. It is not a person and no human reads your conversation as it happens. Where you are interacting with AI, Avenize labels that surface rather than implying a human is present.'),
        ],
      },
      {
        title: 'Two kinds of intelligence, with different guarantees',
        blocks: [
          p('Avenize produces intelligence in two distinct ways, and they should not be confused with each other.'),
          ul([
            'Deterministic intelligence — computed by database queries over your own records. Business health scores, recommendations, diagnoses, cash-flow forecasts and value-ledger figures are produced this way. The same data yields the same answer, and every figure traces to a record you can open. This is not AI-generated.',
            'AI-assisted output — text produced by a language model, used where natural language is genuinely required: drafting, summarising a recording, or answering a free-form question that does not map to a stored metric.',
          ]),
        ],
      },
      {
        title: 'Where AI is used',
        blocks: [
          table(
            ['Surface', 'What it produces', 'What it receives'],
            [
              ['Sarah (Ask Avenize)', 'A natural-language answer', 'Your question plus business context assembled from your own records using your own credentials'],
              ['Meeting transcription', 'Transcript, summary, extracted decisions and actions', 'The recording you chose to process'],
              ['Capture processing', 'A transcript of a voice note, or text read from an image', 'The audio or image file you attached'],
              ['Intent parsing', 'Structured fields from a plain-language note', 'The text of the note you submitted'],
            ],
            'AI-assisted surfaces'
          ),
        ],
      },
      {
        title: 'Grounding, and its limits',
        blocks: [
          p('Sarah is built to answer from the business context assembled from your own records. When the context does not contain the answer, the intended behaviour is to say so and name the action that would create the missing data rather than invent a figure. Prompts sent to language models carry an explicit instruction not to invent values absent from the supplied context.'),
          p('No grounding rule is perfect. Treat AI-assisted text as a draft to verify. Deterministic values are labelled as facts in the interface and are the authoritative ones.'),
        ],
      },
      {
        title: 'Human review before consequential actions',
        blocks: [
          p('Where an AI suggestion would change something that matters, Avenize routes it through review: the system suggests, a person confirms, and only then does the system execute. Actions proposed by Sarah enter an approval flow rather than executing silently.'),
        ],
      },
      {
        title: 'Providers, training and retention',
        blocks: [
          p('Where an AI feature is enabled, the relevant content is sent to the configured model provider. The categories of provider Avenize engages, and what each handles, are listed in the subprocessors list. Whether a given provider retains submitted content for its own purposes is governed by that provider\'s own terms.'),
          links([{ label: 'Subprocessors', to: '/legal/subprocessors' }]),
          p('Avenize does not use your business data to train AI models.'),
        ],
      },
      {
        title: 'What Avenize does not do',
        blocks: [
          ul([
            'It does not present AI output as human output.',
            'It does not let AI execute consequential actions without human confirmation.',
            'It does not send payment credentials or card details to any AI provider.',
            'It does not use AI to decide whether a payment succeeded — that is a server-side verification against the payment provider.',
          ]),
        ],
      },
    ],
  },

  '/legal/security': {
    sections: [
      {
        title: 'How this page is written',
        blocks: [
          p('This page lists controls Avenize actually implements. It does not use unquantifiable superlatives about security, because no system can honestly guarantee them and a claim of that kind tells you nothing about how the system behaves.'),
        ],
      },
      {
        title: 'Authentication',
        blocks: [
          ul([
            'Email and password sign-in with confirmation, plus OAuth providers.',
            'Two-factor authentication (TOTP) can be enabled per account, and a session must complete the second factor before entering the product.',
            'Passkeys (WebAuthn) can be registered as a phishing-resistant sign-in method.',
            'Repeated failed sign-in attempts are rate-limited.',
          ]),
        ],
      },
      {
        title: 'Authorisation and tenant isolation',
        blocks: [
          p('Every business record is scoped to a business, and the database enforces that scope with row-level security rather than trusting the browser. A user belonging to one business cannot read or write another business\'s rows even by calling the API directly with valid credentials. Privileged operations run in database functions that re-check the caller\'s membership before acting.'),
        ],
      },
      {
        title: 'Encryption',
        blocks: [
          p('Traffic between your browser and Avenize is served over HTTPS with HSTS enabled. Data is stored on a managed Postgres platform that encrypts data at rest. Avenize never stores payment card details — card data is handled by the payment provider on its own infrastructure.'),
        ],
      },
      {
        title: 'Browser security headers',
        blocks: [
          table(
            ['Header', 'Purpose'],
            [
              ['Content-Security-Policy', 'Restricts which origins may supply scripts and resources'],
              ['Strict-Transport-Security', 'Forces HTTPS for future requests'],
              ['X-Content-Type-Options', 'Prevents MIME-type sniffing'],
              ['X-Frame-Options', 'Prevents the app being framed by another site'],
              ['Referrer-Policy', 'Limits referrer information sent to third parties'],
              ['Permissions-Policy', 'Restricts access to browser features such as camera and microphone'],
              ['Cross-Origin-Opener-Policy', 'Isolates the browsing context from other origins'],
              ['Cross-Origin-Resource-Policy', 'Restricts who may embed Avenize resources'],
            ],
            'Headers applied to responses'
          ),
        ],
      },
      {
        title: 'Secrets and privileged credentials',
        blocks: [
          p('Provider secrets — payment keys, email keys, model provider keys — are held in server-side configuration and never sent to the browser. The browser holds only the public API key the database is designed to accept, and row-level security is the boundary that makes that safe.'),
        ],
      },
      {
        title: 'Monitoring, logging and audit',
        blocks: [
          ul([
            'Application errors are recorded with severity so platform issues are visible to operators.',
            'Security-relevant events such as failed sign-ins and permission changes are logged.',
            'Changes to significant records are written to an audit trail.',
            'Third-party error reporting only occurs when it is configured for the deployment.',
          ]),
        ],
      },
      {
        title: 'Backups and recovery',
        blocks: [
          p('Data is stored on a managed platform that performs automated backups. The database schema is maintained as versioned migrations, so it can be rebuilt from source and reconciled against a running database rather than being an undocumented artefact.'),
        ],
      },
      {
        title: 'Vulnerability management and responsible disclosure',
        blocks: [
          p('Every change is checked automatically for schema drift, design consistency and security invariants, and dependency and static analysis checks run in continuous integration. If you believe you have found a vulnerability, please report it through our contact form rather than testing it against other customers\' data.'),
          links([{ label: 'Report a vulnerability', to: '/contact' }]),
        ],
      },
    ],
  },

  '/legal/subprocessors': {
    sections: [
      {
        title: 'What this page lists',
        blocks: [
          p('These are the third parties that process data on Avenize\'s behalf. Only providers actually used are listed. Each entry names the provider, the purpose it serves and the data it handles.'),
        ],
      },
      {
        title: 'Infrastructure and data',
        blocks: [
          table(
            ['Provider', 'Purpose', 'Data processed'],
            [
              ['Supabase', 'Database, authentication and file storage', 'Account data, business records, uploaded files, authentication metadata'],
              ['Cloudflare', 'Edge hosting and delivery of the web application', 'Request metadata such as IP address and user agent'],
            ],
            'Hosting and data providers'
          ),
        ],
      },
      {
        title: 'Payments',
        blocks: [
          table(
            ['Provider', 'Purpose', 'Data processed'],
            [
              ['Paddle', 'Card payments in the USD rail, including tax handling', 'Billing details, transaction records; card data is handled by Paddle and never stored by Avenize'],
              ['Paystack', 'Card and transfer payments in the NGN rail', 'Billing details, transaction records; card data is handled by Paystack and never stored by Avenize'],
            ],
            'Payment providers'
          ),
        ],
      },
      {
        title: 'Communications and measurement',
        blocks: [
          table(
            ['Provider', 'Purpose', 'Data processed'],
            [
              ['Resend', 'Delivery of transactional email', 'Recipient address and the content of the message'],
              ['Google Analytics 4', 'Aggregate product analytics and campaign measurement', 'Usage events, only after analytics consent is granted'],
              ['Sentry', 'Error monitoring, where enabled for the deployment', 'Error details and technical context; configured to avoid personal data'],
            ],
            'Communications and analytics providers'
          ),
        ],
      },
      {
        title: 'AI processing',
        blocks: [
          p('Where an AI-assisted feature is enabled, content submitted to it is sent to the configured model provider for processing. That provider is identified in the deployment configuration, and Avenize\'s deterministic intelligence — health scores, recommendations, diagnoses and forecasts — requires no external AI provider at all.'),
          p('The provider\'s own terms govern how long it retains submitted content. Those terms are published by the provider and should be read directly; Avenize selects providers that contractually restrict the use of submitted content to providing the service.'),
        ],
      },
      {
        title: 'Changes to this list',
        blocks: [
          p('Avenize will update this page before adding a subprocessor that handles personal data, and will give notice to customers who have asked to be informed.'),
        ],
      },
    ],
  },

  '/legal/data-processing': {
    sections: [
      {
        title: 'Roles',
        blocks: [
          p('For the account and billing data of the business that contracts with Avenize, that business acts as controller and Avenize acts as processor. For the data the business enters about its own customers, contacts and employees, the business is the controller and Avenize is the processor acting on its instructions.'),
          p('For a small set of data — such as the records needed to operate the platform securely and to meet our own legal obligations — Avenize acts as controller.'),
        ],
      },
      {
        title: 'Instructions',
        blocks: [
          p('Avenize processes business data only on the documented instructions of the controller: providing the service, securing it, supporting it and meeting legal obligations. We do not use it for our own purposes, we do not sell it, and we do not use it to train AI models.'),
        ],
      },
      {
        title: 'Confidentiality',
        blocks: [
          p('Access to business data is limited to personnel who need it to operate or support the service, and who are bound by confidentiality obligations.'),
        ],
      },
      {
        title: 'Security',
        blocks: [
          p('Avenize applies the technical and organisational measures described in our security documentation, including database-enforced tenant isolation, encryption in transit and at rest, and audit logging of significant changes.'),
          links([{ label: 'Security', to: '/legal/security' }]),
        ],
      },
      {
        title: 'Subprocessors',
        blocks: [
          p('Avenize engages the subprocessors listed in the subprocessors list. They are bound to equivalent obligations, and the list is kept current so a controller can review it.'),
          links([{ label: 'Subprocessors', to: '/legal/subprocessors' }]),
        ],
      },
      {
        title: 'International transfers',
        blocks: [
          p('Data may be processed outside the controller\'s jurisdiction by the providers named on the data storage page. Where a transfer leaves a jurisdiction with data-protection legislation, it relies on the provider\'s contractual transfer mechanisms.'),
        ],
      },
      {
        title: 'Data-subject rights',
        blocks: [
          p('Avenize provides tooling that lets a controller export and delete data, and will assist a controller in responding to a request from an individual whose data appears in their workspace. Requests made directly to Avenize that concern a business\'s records will be referred to that business.'),
        ],
      },
      {
        title: 'Breach cooperation',
        blocks: [
          p('If Avenize becomes aware of a personal-data breach affecting a controller\'s data, it will notify that controller without undue delay and provide the information needed for the controller to meet its own notification obligations.'),
        ],
      },
      {
        title: 'Deletion and return on termination',
        blocks: [
          p('On termination, a controller can export its data and then request deletion. Data is removed as described on the retention and deletion pages, except where Avenize is required to retain it by law.'),
        ],
      },
      {
        title: 'Audit and cooperation',
        blocks: [
          p('Avenize will cooperate with a controller\'s reasonable requests to demonstrate compliance with these obligations. This addendum describes obligations that vary by jurisdiction and has not yet been reviewed by qualified counsel.'),
        ],
      },
    ],
  },

  '/legal/data-storage': {
    sections: [
      {
        title: 'Where Avenize runs',
        blocks: [
          p('The web application is served from Cloudflare\'s edge network on avenize.com. Business data is stored in a managed Postgres database provided by Supabase, with files held in Supabase storage.'),
        ],
      },
      {
        title: 'How data is isolated between businesses',
        blocks: [
          p('Every business record is scoped to a business, and the database enforces that scope with row-level security rather than trusting the browser. A user belonging to one business cannot read or write another business\'s rows even by calling the API directly with valid credentials. This is enforced in the database, so it holds regardless of what the client does.'),
        ],
      },
      {
        title: 'Encryption',
        blocks: [
          p('Traffic between your browser and Avenize is served over HTTPS with HSTS enabled. Data is encrypted at rest by the storage platform. Payment card details are never stored by Avenize — they are handled by the payment provider on its own infrastructure.'),
        ],
      },
      {
        title: 'Access control',
        blocks: [
          p('Access to production data is limited to personnel who need it to operate and support the service. Provider secrets are held in server-side configuration and are never delivered to the browser.'),
        ],
      },
      {
        title: 'Backups',
        blocks: [
          p('The database platform performs automated backups. Because the schema is maintained as versioned migrations rather than by hand, the database structure can be rebuilt from source and reconciled against a running instance.'),
        ],
      },
      {
        title: 'International transfers',
        blocks: [
          p('Depending on your location, data may be processed outside your country by the providers named on this page. Where a transfer leaves a jurisdiction with data-protection legislation, it relies on the provider\'s contractual transfer mechanisms.'),
        ],
      },
      {
        title: 'Retention, deletion and export',
        blocks: [
          p('Storage duration is set out in the retention policy. Data can be exported and deleted as described in the export and deletion policies.'),
          links([
            { label: 'Retention', to: '/legal/data-retention' },
            { label: 'Export', to: '/legal/data-export' },
            { label: 'Deletion', to: '/legal/data-deletion' },
          ]),
        ],
      },
    ],
  },

  '/legal/data-retention': {
    sections: [
      {
        title: 'Why retention differs by category',
        blocks: [
          p('Avenize keeps different data for different lengths of time because the obligations differ. Accounting and tax rules require billing records to survive longer than the account itself, while operational logs are only useful for a short period.'),
        ],
      },
      {
        title: 'Retention schedule',
        blocks: [
          table(
            ['Category', 'Kept while', 'After cancellation'],
            [
              ['Account and profile data', 'Your account is active', 'Removed when deletion is completed'],
              ['Business records you entered', 'Your account is active', 'Kept for a short recovery window, then removed on request or at the end of that window'],
              ['Uploaded files and documents', 'Your account is active', 'Removed with the records they belong to'],
              ['Billing and payment records', 'Your account is active', 'Retained after cancellation where accounting and tax law requires it'],
              ['Usage and analytics events', 'Your account is active', 'Removed with the account'],
              ['Operational logs and error records', 'A short operational window', 'Expire automatically'],
              ['Security and audit records', 'As required for security and accountability', 'Retained where needed to demonstrate compliance'],
            ],
            'Retention by category'
          ),
        ],
      },
      {
        title: 'What happens when you cancel',
        blocks: [
          p('Cancelling stops renewal; access continues to the end of the period you have paid for. Your data is not deleted at the moment of cancellation. You can export it during and after the paid period, and deletion is then completed on request or at the end of the recovery window.'),
        ],
      },
      {
        title: 'What we cannot delete on request',
        blocks: [
          p('Billing records that we are legally required to keep are retained even after an account closes. Where that applies, we will tell you which records are affected and for how long.'),
        ],
      },
      {
        title: 'Backups',
        blocks: [
          p('Deletion is applied to live data immediately. Copies may persist briefly in automated backups until those backups rotate out, after which they are no longer recoverable.'),
        ],
      },
    ],
  },

  '/legal/data-export': {
    sections: [
      {
        title: 'Getting a copy of your data',
        blocks: [
          p('You can export your business data from inside Avenize. Export is available to the owner and administrators of a business, because the export contains the whole workspace.'),
        ],
      },
      {
        title: 'What an export contains',
        blocks: [
          p('An export contains the records your business holds: contacts, leads, deals, invoices and payments, tasks, staff and the other module data you have entered. It is provided in a structured, machine-readable form so it can be moved elsewhere.'),
        ],
      },
      {
        title: 'Timing',
        blocks: [
          p('Exports are generated from live data. Large workspaces take longer, and the export is delivered when it is complete rather than blocking the interface.'),
        ],
      },
      {
        title: 'If you cannot use the export tool',
        blocks: [
          p('If you are unable to run an export — for example because your access has already ended — contact us and we will arrange it, subject to confirming that you are entitled to the data.'),
        ],
      },
    ],
  },

  '/legal/data-deletion': {
    sections: [
      {
        title: 'How to request deletion',
        blocks: [
          p('The owner of a business can request deletion of that business and its data. Requests are made through our contact form from the account that owns the workspace, so we can confirm the request is genuine.'),
          links([{ label: 'Request deletion', to: '/contact' }]),
        ],
      },
      {
        title: 'What is deleted',
        blocks: [
          p('Deletion removes the business records you entered, the uploaded files belonging to them, and the account and profile data for the users of that business, except for the categories listed below.'),
        ],
      },
      {
        title: 'What is retained, and why',
        blocks: [
          table(
            ['Retained', 'Reason'],
            [
              ['Billing and payment records', 'Accounting and tax law requires them to be kept for a set period'],
              ['Security and audit records', 'Needed to demonstrate that access and changes were legitimate'],
              ['Aggregate counts with no personal data', 'Platform statistics that no longer identify anyone'],
            ],
            'Data retained after deletion'
          ),
        ],
      },
      {
        title: 'Timing and backups',
        blocks: [
          p('Live data is removed when the request is processed. Copies may persist briefly in automated backups until those rotate out, after which they cannot be recovered.'),
        ],
      },
      {
        title: 'Consequences',
        blocks: [
          p('Deletion is irreversible. Once it is complete the workspace and its records cannot be restored, and any user of that business loses access. Export your data first if you may need it.'),
        ],
      },
      {
        title: 'Individual requests',
        blocks: [
          p('If you are an individual whose details appear in a business\'s workspace — as a customer, contact or employee — that business is the controller of those records. Avenize will refer your request to them and assist them in responding.'),
        ],
      },
    ],
  },

  '/legal/acceptable-use': {
    sections: [
      {
        title: 'The standard',
        blocks: [
          p('Avenize is business software. Use it lawfully and in a way that does not harm other people or the service. This policy forms part of the terms of service.'),
        ],
      },
      {
        title: 'Prohibited activity',
        blocks: [
          ul([
            'Illegal activity, or using Avenize to plan, record or conceal it.',
            'Fraud, including misrepresenting transactions, invoices or identities.',
            'Abuse, harassment or threats directed at any person.',
            'Attempting to access an account, business or record you are not authorised to access.',
            'Sharing or reselling credentials, or using another person\'s account.',
            'Uploading or distributing malware, or any code intended to damage systems.',
            'Automated scraping or bulk extraction that degrades the service for others.',
            'Circumventing security controls, rate limits or plan restrictions.',
            'Using the AI features to generate unlawful content, or to impersonate a person in a way intended to deceive.',
            'Entering data you have no lawful right to hold, including personal data collected without a lawful basis.',
          ]),
        ],
      },
      {
        title: 'Your responsibilities',
        blocks: [
          p('You are responsible for what you and your users put into Avenize, for holding the rights to it, and for complying with the law that applies to your business — including data-protection and marketing rules that govern your own customers\' data.'),
        ],
      },
      {
        title: 'Enforcement',
        blocks: [
          p('Where this policy is broken we may suspend or terminate access, remove content, or report the matter where the law requires it. Where it is reasonable to do so we will raise the issue with you first and give you the chance to correct it.'),
        ],
      },
      {
        title: 'Reporting abuse',
        blocks: [
          p('Report abuse through our contact form. If you believe a security vulnerability exists, report it there rather than testing it against other customers\' data.'),
          links([{ label: 'Report abuse', to: '/contact' }]),
        ],
      },
    ],
  },

  '/legal/refunds': {
    sections: [
      {
        title: 'Our position',
        blocks: [
          p('Avenize is a subscription service, and a refund is not automatic simply because a subscription is no longer wanted. What we will do is be clear about the circumstances in which we refund, and honour them.'),
        ],
      },
      {
        title: 'When we refund',
        blocks: [
          ul([
            'A duplicate charge, or a charge made in error.',
            'A charge for a period in which the service was materially unavailable because of a fault on our side.',
            'A charge taken after a cancellation you had already made.',
            'Where the law that applies to your purchase gives you a right to cancel within a set period.',
          ]),
        ],
      },
      {
        title: 'When we do not',
        blocks: [
          ul([
            'A period of the subscription that has already been used.',
            'A change of mind after the statutory cancellation period, where one applies.',
            'Failure to cancel before an automatic renewal you were told about.',
          ]),
        ],
      },
      {
        title: 'How to request one',
        blocks: [
          p('Contact us with the payment reference, the amount and the reason. We will confirm the outcome and, where a refund is due, process it through the payment provider that handled the original transaction. Timing of the funds appearing depends on that provider and your bank.'),
        ],
      },
      {
        title: 'Taxes and fees',
        blocks: [
          p('Refunds are made for the amount charged. Where tax was collected on the transaction, the refund is handled in line with the payment provider\'s process.'),
        ],
      },
    ],
  },

  '/legal/cancellation': {
    sections: [
      {
        title: 'How to cancel',
        blocks: [
          p('The owner or an administrator of a business can cancel from the subscription area of Avenize. Cancellation stops the subscription renewing; it does not immediately end access.'),
        ],
      },
      {
        title: 'When access ends',
        blocks: [
          p('Access continues to the end of the period you have already paid for. After that the plan reverts and paid features stop. You are not charged again.'),
        ],
      },
      {
        title: 'Your data after cancellation',
        blocks: [
          p('Cancelling does not delete your data. Your workspace remains accessible for the remainder of the paid period, and you can export it. Deletion is a separate request, described in the deletion policy.'),
          links([{ label: 'Deletion', to: '/legal/data-deletion' }]),
        ],
      },
      {
        title: 'Reinstating',
        blocks: [
          p('If you cancel and later resume within the period in which your data is retained, your workspace is still there. After deletion it cannot be restored.'),
        ],
      },
      {
        title: 'Failed payments',
        blocks: [
          p('If a payment fails we may retry it and may suspend paid features until it succeeds. A failed payment does not cause your data to be deleted.'),
        ],
      },
    ],
  },

  '/legal/contact': {
    sections: [
      {
        title: 'Reaching us',
        blocks: [
          p('Use our contact form for any of the matters below. Include your business name and, where relevant, the payment reference or account email so we can locate your record.'),
          links([{ label: 'Contact us', to: '/contact' }]),
        ],
      },
      {
        title: 'What to use it for',
        blocks: [
          table(
            ['Matter', 'What to include'],
            [
              ['Privacy or data-protection request', 'What you are asking for, and the account or business it concerns'],
              ['Security report', 'What you found and how to reproduce it; please do not test against other customers\' data'],
              ['Billing, refund or cancellation', 'Payment reference, amount and the issue'],
              ['Data export or deletion', 'The business concerned and confirmation you are entitled to request it'],
              ['General support', 'What you were doing, what happened and what you expected'],
            ],
            'Contact routing'
          ),
        ],
      },
      {
        title: 'Response',
        blocks: [
          p('We aim to acknowledge requests promptly and to resolve them within the time the law allows where a statutory deadline applies. Rights requests are prioritised.'),
        ],
      },
    ],
  },
}

export function hasLegalContent(path: string): boolean {
  return Boolean(LEGAL_CONTENT[path])
}
