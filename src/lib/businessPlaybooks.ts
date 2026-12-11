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
