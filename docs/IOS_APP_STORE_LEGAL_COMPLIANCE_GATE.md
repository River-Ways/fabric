# Avenize iOS Legal & App Store Compliance Gate

This gate is part of release readiness. It does not replace legal counsel or App Store Connect declarations.

## Implemented in the product

- Privacy Policy at `/privacy`.
- Terms of Service at `/terms`.
- Cookie Policy at `/cookies`.
- Legal operations at `/app/legal`.
- Versioned legal documents stored in `legal_documents`.
- Immutable acceptance evidence in `legal_acceptances`.
- Privacy consent history in `privacy_consents`.
- Privacy-rights requests in `privacy_requests`.
- In-app account deletion request workflow in `account_deletion_requests`.
- Recording consent records in `recording_consents`.
- Retention rules in `avenize_retention_rules`.
- Material subprocessor register in `avenize_subprocessors`.
- Server-side deletion request RPC with authenticated-only execution.
- RLS on all compliance-control tables.

## Documents

- Terms of Service
- End User License Agreement
- Privacy Policy
- Data Processing Addendum
- Acceptable Use Policy
- Refund & Cancellation Policy
- Cookie Policy
- AI & Sarah Terms
- Recording & Meeting Policy
- Intellectual Property Policy
- Security & Incident Policy
- Data Retention & Deletion Policy
- Subprocessor Register
- Service Level Framework
- Enterprise MSA Framework

## Apple submission checklist

Before submission, App Store Connect must be completed from the actual production iOS build and actual production SDK/provider inventory:

- Privacy Policy URL is public and reachable.
- Privacy declarations cover the app and third-party SDKs.
- User privacy choices URL points to the public privacy/rights surface where appropriate.
- Account creation has an in-app deletion path.
- Deletion explains retention exceptions and subscription cancellation.
- If Sign in with Apple is enabled, token revocation is implemented as part of final deletion.
- Every sensitive permission has a purpose string and an alternative where practical.
- Third-party AI sharing is disclosed before personal data is sent and consent is obtained where required.
- App Tracking Transparency is implemented if the actual app performs tracking under Apple's definition.
- Subscription metadata, pricing and purchase flow match the actual implementation.
- App Review notes include working test credentials and any special business/enterprise access instructions.
- The app is submitted by the legal entity that owns or has licensed the relevant IP.
- All third-party assets, fonts, SDKs and content have documented licenses.
- The public legal documents use the actual contracting entity and address before launch.

## Important operational rule

No legal document should claim a certification (for example SOC 2, GDPR compliance, PCI certification) unless Avenize actually holds that certification or has a verified legal basis for the claim. Technical controls reduce risk; they do not by themselves establish legal compliance.
