export type BusinessPlaybookSection = {
  heading: string
  guidance: string
}

export type BusinessPlaybook = {
  id: string
  category: string
  title: string
  icon: string
  summary: string
  outcome: string
  sections: BusinessPlaybookSection[]
}

export const BUSINESS_PLAYBOOKS: BusinessPlaybook[] = [
  {
    id: 'business-audit',
    category: 'Start here',
    title: 'The 7-Step Business Audit',
    icon: '🧭',
    summary: 'Build an evidence-led picture of the business, its biggest constraint and the next improvement to make.',
    outcome: 'A documented diagnosis, prioritized action and 90-day review baseline.',
    sections: [
      { heading: '1. Margin leak', guidance: 'Review the last 90 days of revenue, direct costs, operating costs, discounts, unpaid invoices and delivery effort. Name one material leak only when the records support it. Record the evidence, period and missing data.' },
      { heading: '2. Blind-spot map', guidance: 'List neglected workflows, unresolved risks, overdue commitments and decisions repeatedly deferred. Separate observed facts from hypotheses and rank only where impact can be evidenced.' },
      { heading: '3. Positioning pressure test', guidance: 'Document the target customer, problem solved, promised outcome, proof, alternatives and reasons prospects decline. Mark assumptions that need customer interviews.' },
      { heading: '4. Growth-cycle review', guidance: 'Compare activity with outcomes: qualified leads, conversion, repeat purchases, delivery completion and collected revenue. Do not treat activity as growth without an outcome link.' },
      { heading: '5. Highest-leverage bet', guidance: 'Choose one testable 90-day improvement. State the owner, baseline, target, resources, dependencies and what work will stop or be reduced to fund it.' },
      { heading: '6. Pricing and profitability', guidance: 'Compare realized prices with direct delivery costs, discounts, rework, payment fees and support effort. Identify segments or offers with insufficient evidence separately.' },
      { heading: '7. Quarterly alignment', guidance: 'Save the baseline, decisions, owners and targets. Revisit after 90 days, compare actual outcomes, explain drift and choose the next single corrective priority.' },
    ],
  },
  {
    id: 'cash-flow-clarity',
    category: 'Know your numbers',
    title: 'Cash-Flow Clarity',
    icon: '💰',
    summary: 'Understand what is billed, what has been collected, what is due and what may constrain cash.',
    outcome: 'A weekly cash review with named receivables, obligations and follow-up owners.',
    sections: [
      { heading: 'Receivables', guidance: 'Review open invoices by due date, age, customer and balance. Separate billed revenue from cash actually received.' },
      { heading: 'Expected inflows', guidance: 'Record expected collection dates and confidence using customer commitments and payment history. Do not count unconfirmed pipeline as cash.' },
      { heading: 'Obligations', guidance: 'List approved expenses, payroll, tax, supplier and debt obligations with due dates and evidence.' },
      { heading: 'Actions', guidance: 'Assign collection follow-ups and payment decisions to authorized owners. Record decisions and outcomes.' },
      { heading: 'Weekly measures', guidance: 'Track opening cash, collected cash, paid obligations, overdue receivables and closing cash using a consistent period.' },
    ],
  },
  {
    id: 'client-onboarding',
    category: 'Run the work',
    title: 'Client Onboarding Workflow',
    icon: '🤝',
    summary: 'Create a consistent path from a signed agreement to a customer ready for delivery.',
    outcome: 'A repeatable onboarding checklist with clear owners and handoff evidence.',
    sections: [
      { heading: 'Before kickoff', guidance: 'Confirm the agreement, scope, payment terms, decision-maker, required documents and delivery owner.' },
      { heading: 'Collect information', guidance: 'Request only information needed to deliver the service. Track what is received, missing, sensitive or awaiting approval.' },
      { heading: 'Create the workspace', guidance: 'Set up the customer record, project, tasks, key dates and authorized collaborators. Verify access before sharing.' },
      { heading: 'Kickoff and expectations', guidance: 'Confirm outcomes, milestones, communication channels, response expectations, dependencies and escalation route.' },
      { heading: 'Handoff', guidance: 'Record acceptance criteria and the person responsible for moving the customer into active delivery.' },
    ],
  },
  {
    id: 'lead-follow-up',
    category: 'Win more work',
    title: 'Lead Response and Follow-Up',
    icon: '📈',
    summary: 'Reduce missed opportunities with a clear, respectful lead-response process.',
    outcome: 'A measurable lead pipeline with next actions and follow-up ownership.',
    sections: [
      { heading: 'Capture', guidance: 'Record source, contact permission, request, timestamp and assigned owner for each genuine enquiry.' },
      { heading: 'Qualify', guidance: 'Establish need, fit, urgency, budget or buying process where appropriate. Do not invent qualification details.' },
      { heading: 'Respond', guidance: 'Set a realistic response commitment and use approved, relevant messages. Respect opt-outs and communication preferences.' },
      { heading: 'Follow through', guidance: 'Create dated next actions, record responses and close the loop when a prospect declines or becomes inactive.' },
      { heading: 'Measure', guidance: 'Review qualified leads, response time, conversion, reasons lost and collected revenue by source.' },
    ],
  },
  {
    id: 'service-delivery',
    category: 'Run the work',
    title: 'Service Delivery Playbook',
    icon: '⚙️',
    summary: 'Make recurring service delivery visible, consistent and easier to improve.',
    outcome: 'A documented delivery standard, quality checks and escalation path.',
    sections: [
      { heading: 'Define the promise', guidance: 'Describe the deliverable, scope boundaries, customer responsibilities and acceptance criteria.' },
      { heading: 'Map the workflow', guidance: 'List the steps, owner, required inputs, handoffs, dependencies and expected completion evidence.' },
      { heading: 'Quality controls', guidance: 'Define checks before work is marked complete. Record defects, rework and customer feedback.' },
      { heading: 'Exceptions', guidance: 'Document how delays, scope changes, complaints and safety or compliance concerns are escalated.' },
      { heading: 'Improve', guidance: 'Review cycle time, on-time completion, rework and customer outcomes. Change the process only with an accountable owner.' },
    ],
  },
  {
    id: 'inventory-planning',
    category: 'Know your numbers',
    title: 'Inventory and Replenishment',
    icon: '📦',
    summary: 'Improve stock availability without tying up more cash than the business can support.',
    outcome: 'A repeatable stock review with reorder decisions and supplier follow-up.',
    sections: [
      { heading: 'Stock truth', guidance: 'Reconcile physical stock, recorded on-hand quantity, reserved quantity and available-to-sell quantity.' },
      { heading: 'Demand', guidance: 'Review sales velocity, seasonality where sufficient history exists, open orders and known demand changes.' },
      { heading: 'Reorder decision', guidance: 'Use lead time, minimum order quantity, safety stock policy, cash constraints and current commitments.' },
      { heading: 'Supplier risk', guidance: 'Track supplier reliability, price changes, delivery variance and alternative supply options.' },
      { heading: 'Measure', guidance: 'Monitor stockouts, excess/slow stock, inventory accuracy and cash tied up in inventory.' },
    ],
  },
  {
    id: 'automation-roi',
    category: 'For builders',
    title: 'Automation ROI Assessment',
    icon: '🤖',
    summary: 'Find out whether a workflow is worth automating before spending time or money building it.',
    outcome: 'A prioritized automation case with a measurable baseline and stop/go decision.',
    sections: [
      { heading: 'Describe the workflow', guidance: 'Record trigger, volume, steps, systems, exceptions, handoffs, owner and failure consequences.' },
      { heading: 'Measure the baseline', guidance: 'Estimate time per run from observation, frequency, error rate, rework and current cost. Label estimates clearly.' },
      { heading: 'Check the value', guidance: 'Estimate potential time saved and quality improvement. Include build, support, integration, security and change-management costs.' },
      { heading: 'Assess risk', guidance: 'Identify personal data, financial authority, irreversible actions, access boundaries and cases requiring human approval.' },
      { heading: 'Pilot and decide', guidance: 'Run a limited pilot, compare results with the baseline and retain a manual fallback. Expand only when evidence supports it.' },
    ],
  },
  {
    id: 'quarterly-alignment',
    category: 'Improve your business',
    title: '90-Day Business Alignment',
    icon: '🗓️',
    summary: 'Turn a one-off review into a recurring cycle of targets, evidence and corrective action.',
    outcome: 'A quarterly review record with baseline, actuals, lessons and next priorities.',
    sections: [
      { heading: 'Revisit the baseline', guidance: 'Bring forward the prior review, targets, definitions, data sources and accountable owners.' },
      { heading: 'Compare actuals', guidance: 'Compare like-for-like periods. Show actual, target, variance and source for every measure.' },
      { heading: 'Explain drift', guidance: 'Separate verified causes from hypotheses. Record what changed, what did not and what remains unknown.' },
      { heading: 'Keep or change priorities', guidance: 'Decide what to continue, stop or change. Limit new priorities to the capacity the business can realistically fund.' },
      { heading: 'Commit', guidance: 'Set the next 90-day targets, owners, milestones and review date. Record decisions in the business knowledge base.' },
    ],
  },
  {
    id: 'candidate-cv-review',
    category: 'Develop your people',
    title: 'CV and Candidate Review',
    icon: '📄',
    summary: 'Review candidate evidence consistently against the actual requirements of a role.',
    outcome: 'A structured, human-reviewed candidate scorecard with traceable evidence and interview questions.',
    sections: [
      { heading: 'Define role criteria', guidance: 'Break the job description into essential and desirable skills, qualifications, experience and role outcomes. Define the scoring rubric before reviewing applicants.' },
      { heading: 'Extract candidate evidence', guidance: 'Record stated qualifications, roles, dates, responsibilities, skills and certifications with page or section references. Mark missing or ambiguous details as unknown; do not infer them.' },
      { heading: 'Compare against requirements', guidance: 'Score only job-related criteria using the same rubric for every applicant. Distinguish direct evidence, transferable experience, unsupported claims and missing evidence.' },
      { heading: 'Prepare follow-up', guidance: 'Generate consistent interview questions to clarify gaps or validate relevant experience. Give candidates an opportunity to correct inaccurate information.' },
      { heading: 'Human decision and retention', guidance: 'A trained reviewer records the rationale and decision. AI assistance must not autonomously reject candidates. Restrict access to CVs and apply a documented retention/deletion schedule.' },
    ],
  },
  {
    id: 'employee-onboarding',
    category: 'Develop your people',
    title: 'New Employee Onboarding',
    icon: '👋',
    summary: 'Coordinate the employee journey from accepted offer through the first 90 days.',
    outcome: 'A role-specific onboarding plan with owners, access approvals, learning milestones and probation check-ins.',
    sections: [
      { heading: 'Before the start date', guidance: 'Confirm accepted offer, contract, start date, reporting manager, required documents and lawful checks. Assign each preparation task and due date.' },
      { heading: 'First day', guidance: 'Welcome the employee, explain the organization, introduce the team, confirm equipment and approved system access, and explain how to ask for help.' },
      { heading: 'First week', guidance: 'Review role outcomes, responsibilities, working arrangements, policies, security expectations, communication channels and essential training.' },
      { heading: '30 and 60 days', guidance: 'Schedule manager check-ins, clarify expectations, review training progress, remove blockers and record agreed support actions.' },
      { heading: '90-day review', guidance: 'Review agreed role objectives and evidence, invite employee feedback, record the decision and next development plan. Apply local employment law and contract terms; do not assume one probation rule fits every jurisdiction.' },
      { heading: 'Access and privacy', guidance: 'Grant least-privilege access only after authorization. Record acknowledgments, but never store passwords, authentication secrets or unnecessary identity documents in general notes.' },
    ],
  },
  {
    id: 'policy-sop-protocol-management',
    category: 'Run the work',
    title: 'Company Policies, SOPs and Protocols',
    icon: '📚',
    summary: 'Create, approve, publish and maintain clear company procedures and workplace standards.',
    outcome: 'A controlled policy library with owners, versions, approvals, acknowledgments and review dates.',
    sections: [
      { heading: 'Document the standard', guidance: 'State the purpose, scope, audience, definitions, responsible owner, required steps, exceptions and escalation path in plain language.' },
      { heading: 'Classify and control', guidance: 'Label each item as policy, procedure, SOP, work instruction or guidance. Assign an identifier, version, effective date, review date and document owner.' },
      { heading: 'Review and approve', guidance: 'Route drafts to appropriate legal, HR, safety, security or operational reviewers. Record approvals and unresolved comments before publication.' },
      { heading: 'Publish and acknowledge', guidance: 'Publish the approved version to the relevant roles or teams, notify affected staff, capture acknowledgment and assign required training.' },
      { heading: 'Change and retire', guidance: 'Keep prior versions, document the reason for change, notify affected employees and withdraw obsolete copies without erasing the audit history.' },
      { heading: 'Exceptions and incidents', guidance: 'Provide a safe escalation route, record exceptions with authorization and review recurring incidents for process improvements.' },
    ],
  },
  {
    id: 'reference-verification',
    category: 'Develop your people',
    title: 'Candidate Reference Verification',
    icon: '🔎',
    summary: 'Manage referee details, verification requests, responses and evidence in one auditable process.',
    outcome: 'A reference register with independently checked contact details, status, evidence and reviewer decisions.',
    sections: [
      { heading: 'Obtain authorization', guidance: 'Explain the purpose and scope of checks, obtain appropriate candidate authorization or establish another applicable lawful basis, and record the notice and date.' },
      { heading: 'Register referees', guidance: 'Capture referee name, organization, role, relationship to candidate, contact details, preferred channel and the candidate-provided source. Limit access to authorized recruitment staff.' },
      { heading: 'Verify the source', guidance: 'Where practical, obtain contact details independently from an official organization channel. Record how the referee identity and relationship were checked.' },
      { heading: 'Request and follow up', guidance: 'Send a consistent role-relevant request, track sent date, response due date, reminders and response status. Record attempts without treating silence as a negative reference.' },
      { heading: 'Record findings', guidance: 'Separate referee statements from independently verified facts. Capture dates, role, responsibilities and discrepancies; allow clarification and candidate response where appropriate.' },
      { heading: 'Decision and retention', guidance: 'Use consistent job-related criteria and human review. Record the reviewer, date, outcome and rationale. Apply retention, access and deletion rules; do not label unverified claims as facts.' },
    ],
  },
  {
    id: 'structured-interview-management',
    category: 'Develop your people',
    title: 'Structured Interview Management',
    icon: '🎙️',
    summary: 'Plan, conduct and document consistent, role-relevant interviews across individual and panel interview stages.',
    outcome: 'A repeatable interview plan, question bank, independent scorecards and evidence-based human decision.',
    sections: [
      { heading: '1. Define the role scorecard', guidance: 'Before inviting candidates, agree the role outcomes, essential competencies, observable indicators, scoring anchors and decision threshold. Use the same core criteria for candidates applying to the same role.' },
      { heading: '2. Plan the interview', guidance: 'Select interview stage and format, duration, panel members, candidate accommodations, time zone, meeting location/link and backup contact. Send the candidate an agenda and explain the assessment format.' },
      { heading: '3. Prepare questions', guidance: 'Use a consistent core question set with role-specific follow-ups. Include behavioral, situational and practical questions. Define what a strong, partial and insufficient evidence answer looks like.' },
      { heading: '4. Conduct respectfully', guidance: 'Introduce the panel, explain note-taking or recording, confirm candidate agreement where required, offer reasonable accommodations, ask job-related questions and allow candidate questions. Do not ask prohibited or irrelevant personal questions.' },
      { heading: '5. Capture independent feedback', guidance: 'Each interviewer completes their scorecard independently before panel discussion. Record evidence and examples, not impressions or personality labels. Keep observations separate from interpretations.' },
      { heading: '6. Panel calibration', guidance: 'Compare evidence against the predefined rubric, discuss material disagreements, identify unanswered criteria and decide whether another interview or work sample is justified.' },
      { heading: '7. Decide and communicate', guidance: 'An authorized human decision-maker records the rationale, conflicts of interest, approvals and candidate communication. Provide consistent, respectful closure and retain records only under the approved schedule.' },
    ],
  },
  {
    id: 'interview-ai-use-integrity',
    category: 'Develop your people',
    title: 'Interview AI-Use and Assessment Integrity',
    icon: '🧩',
    summary: 'Set transparent rules for AI-assisted interviews and assess candidate understanding without unreliable surveillance or automated accusations.',
    outcome: 'A disclosed assessment policy, fair practical exercises and documented human clarification process.',
    sections: [
      { heading: 'Set the AI policy first', guidance: 'For each stage, state whether AI is permitted, restricted or prohibited, which tools or assistance are allowed, whether disclosure is expected and how the rule will be applied consistently. Tell candidates before the assessment.' },
      { heading: 'Design for genuine understanding', guidance: 'Use role-relevant follow-up questions, explain-your-reasoning prompts, live problem-solving, practical work samples and discussion of trade-offs. Give equivalent opportunities to candidates.' },
      { heading: 'Permit appropriate AI use', guidance: 'Where AI literacy is part of the role, allow candidates to use approved tools and ask them to explain prompts, verification, limitations, source checking and their own contribution.' },
      { heading: 'Handle concerns fairly', guidance: 'A polished answer, pause, gaze shift, facial movement or speaking pattern is not proof of AI assistance or dishonesty. Record a specific assessment concern only when tied to observable, job-relevant evidence and invite clarification.' },
      { heading: 'Avoid biometric inference', guidance: 'Do not score confidence, honesty, emotion, personality or integrity from facial expressions, eye movements, voice emotion or other biometric/behavioral proxies. Do not use covert monitoring or automated deception detection.' },
      { heading: 'Document decisions', guidance: 'Record the disclosed rules, assessment evidence, follow-up asked, candidate explanation and human decision. Apply the same standard to all candidates and provide an appropriate review route.' },
    ],
  },
  {
    id: 'business-process-discovery',
    category: 'Improve your business',
    title: 'Business Process and Control Discovery',
    icon: '🗺️',
    summary: 'Find undocumented, duplicated, owner-dependent and weakly controlled processes across every department.',
    outcome: 'A prioritized process register with owners, procedures, controls, evidence and improvement actions.',
    sections: [
      { heading: '1. Map the business', guidance: 'List business outcomes, departments, teams, locations, roles, customers, suppliers, systems and regulated obligations. Include informal work that happens outside the software.' },
      { heading: '2. Discover the real workflow', guidance: 'Interview process owners and frontline staff. Trace each process from trigger to outcome, including inputs, decisions, handoffs, exceptions, rework, approvals and records. Observe actual work rather than relying only on policy documents.' },
      { heading: '3. Identify control gaps', guidance: 'Check for missing ownership, unclear authority, single-person dependencies, no approval separation, undocumented exceptions, no reconciliation, weak evidence, missing escalation, unsafe access and absent recovery steps.' },
      { heading: '4. Classify documentation', guidance: 'For each process decide whether it needs a policy (what must be true), procedure (who does what and when), SOP (repeatable steps), work instruction (task-level detail), checklist, form, control or emergency protocol.' },
      { heading: '5. Assess risk and priority', guidance: 'Score impact, likelihood, exposure, frequency, detectability and recovery difficulty. Consider customer harm, worker safety, financial loss, legal exposure, privacy, operational continuity and reputation.' },
      { heading: '6. Assign and approve', guidance: 'Give every process an accountable owner, reviewer, approver, version, effective date, audience, evidence requirement and review date. Separate policy approval from execution where practical.' },
      { heading: '7. Test and improve', guidance: 'Walk through normal, exception and failure scenarios. Confirm staff can find and follow the procedure, controls work, records are retained and owners can recover. Track findings to closure and re-test.' },
    ],
  }
]

export function buildPlaybookText(playbook: BusinessPlaybook): string {
  return [
    playbook.summary,
    `Intended outcome: ${playbook.outcome}`,
    ...playbook.sections.flatMap((section) => [section.heading, section.guidance]),
    'Evidence and decision record',
    'Record the source, period, owner and confidence for material claims. Separate observed facts, inferences, estimates, unknowns and recommendations. Do not invent missing business data.',
  ].join('\n\n')
}

export function buildPlaybookDocument(playbook: BusinessPlaybook) {
  return {
    type: 'doc',
    content: [{
      type: 'paragraph',
      content: [{ type: 'text', text: buildPlaybookText(playbook) }],
    }],
  }
}
