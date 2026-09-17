insert into public.legal_documents(slug,document_type,title,version,jurisdiction,content_markdown) values
('terms-of-service','terms','Avenize Terms of Service','1.0','global',$$Avenize Terms of Service

These terms govern access to and use of Avenize. Customer data remains customer-controlled; Avenize provides software services and does not provide legal, tax, accounting, employment, medical or investment advice. Customers are responsible for lawful use, permissions, and decisions made using the service.

Accounts must be used by authorized users. Customers are responsible for lawful collection and use of data they upload. Avenize may process customer data to provide, secure and maintain the service. AI-generated or automated outputs can be incomplete or incorrect and must be reviewed before consequential use.

Contact: legal@avenize.com$$),
('eula','eula','Avenize End User License Agreement','1.0','global',$$Avenize End User License Agreement

Avenize grants an authorized user a limited, non-exclusive, non-transferable right to use the application during an active entitlement. The software is licensed, not sold. Users may not reverse engineer, resell, sublicense, bypass access controls, or use the application to violate law or third-party rights. For Apple-distributed builds, this EULA operates consistently with Apple's applicable terms and App Store rules.$$),
('privacy-policy','privacy','Avenize Privacy Policy','1.0','global',$$Avenize Privacy Policy

Avenize processes account and identity information, organization and workspace data, CRM and sales records, operational records, financial records, HR data supplied by customers, documents, communications, support information and security/device telemetry needed to provide and secure the platform.

Information is used to provide the service, authenticate users, enforce permissions, process requested transactions, support users, prevent abuse and improve reliability. Customers may be controllers/businesses and Avenize may be a processor/service provider where applicable. Users may request access, export, correction, restriction, objection, portability or erasure subject to lawful exceptions. Contact privacy@avenize.com.$$),
('data-processing-addendum','dpa','Avenize Data Processing Addendum','1.0','global',$$Avenize Data Processing Addendum

Where Avenize acts as processor/service provider, it processes personal data on documented customer instructions, applies appropriate technical and organizational safeguards, restricts access, manages subprocessors, assists with data-subject requests and incidents, and deletes or returns data according to the customer agreement and retention rules. Customers remain responsible for lawful collection, notices and instructions.$$),
('acceptable-use-policy','acceptable_use','Avenize Acceptable Use Policy','1.0','global',$$Avenize Acceptable Use Policy

Do not use Avenize for unlawful activity, fraud, unauthorized access, credential theft, malware, abusive surveillance, infringement, harassment, or attempts to circumvent security controls. Do not upload data you lack authority to process.$$),
('refund-cancellation-policy','refunds','Avenize Refund and Cancellation Policy','1.0','global',$$Avenize Refund and Cancellation Policy

Cancellation and refunds follow the applicable purchase channel, published subscription terms and mandatory law. Apple-billed purchases follow Apple's applicable billing and refund mechanisms. Unauthorized, duplicate or erroneous charges should be reported promptly.$$),
('cookie-policy','cookies','Avenize Cookie Policy','1.0','global',$$Avenize Cookie Policy

Avenize uses essential storage for authentication, security and core functionality. Optional analytics, personalization and marketing technologies are governed by applicable consent requirements and user choices.$$),
('ai-terms','ai','Avenize AI and Sarah Terms','1.0','global',$$Avenize AI and Sarah Terms

Sarah and other AI features provide assistance, not professional advice. Outputs may be wrong, incomplete or outdated. Users must verify consequential outputs. If personal data is sent to a third-party AI service, Avenize will provide the applicable disclosure and obtain consent where required.$$),
('recording-policy','recording','Avenize Recording and Meeting Policy','1.0','global',$$Avenize Recording and Meeting Policy

Recording, transcription and meeting capture may involve personal information. Meeting owners must inform participants and obtain consent required by applicable law before recording. Customers remain responsible for lawful meeting practices and retention.$$),
('intellectual-property-policy','ip','Avenize Intellectual Property Policy','1.0','global',$$Avenize Intellectual Property Policy

Avenize software, branding, product design and proprietary materials remain protected intellectual property of their respective owners. Customers retain rights in customer content. Reports of infringement may be sent to legal@avenize.com.$$),
('security-policy','security','Avenize Security and Incident Policy','1.0','global',$$Avenize Security Policy

Avenize uses access controls, tenant isolation, audit logging, encryption in transit, secure credential handling, least privilege and monitored operational controls. Security incidents are assessed, contained, investigated and notified where required by applicable law or contract.$$),
('retention-policy','retention','Avenize Data Retention and Deletion Policy','1.0','global',$$Avenize Data Retention and Deletion Policy

Avenize retains information only as needed for service delivery, security, contractual obligations and legal requirements. Account deletion removes personal account data that Avenize is not legally required to retain. Organization records, accounting records, security evidence and legal holds may have different retention requirements.$$),
('subprocessors','subprocessors','Avenize Subprocessor Register','1.0','global',$$Avenize Subprocessor Register

Avenize maintains a current register of material service providers that process customer information. The register is exposed through the Legal & Privacy Center and may change as the platform evolves.$$),
('sla','sla','Avenize Service Level Framework','1.0','global',$$Avenize Service Level Framework

Enterprise service levels, support commitments, maintenance windows and service credits are governed by the applicable order form or enterprise agreement.$$),
('master-services-agreement','msa','Avenize Master Services Agreement Framework','1.0','global',$$Avenize Master Services Agreement Framework

Enterprise customers may contract under an MSA with an Order Form, DPA, security addendum, SLA and subprocessor schedule. A signed enterprise agreement controls where it expressly conflicts with general online terms.$$)
on conflict(slug,version,jurisdiction) do update set title=excluded.title,content_markdown=excluded.content_markdown,effective_at=now();
