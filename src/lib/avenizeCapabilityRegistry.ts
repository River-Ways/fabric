export type CapabilityStatus =
  | 'native'
  | 'native-foundation'
  | 'operator-ready'
  | 'closed'

export type CapabilityRisk =
  | 'governed'
  | 'tenant-scoped'
  | 'bounded'
  | 'approval-gated'
  | 'idempotent'
  | 'consent-required'
  | 'evidence-first'
  | 'human-review'
  | 'non-destructive'
  | 'operator-only'

export interface AvenizeCapability {
  id: string
  status: CapabilityStatus
  patterns: string[]
  owner: 'sarah' | 'automation' | 'meetings' | 'brand' | 'content' | 'platform'
  risk: CapabilityRisk
}

export const AVENIZE_CAPABILITIES: readonly AvenizeCapability[] = [
  { id: 'ai-workforce', status: 'native', patterns: ['paperclip', 'agents-sdk'], owner: 'sarah', risk: 'governed' },
  { id: 'business-memory', status: 'native-foundation', patterns: ['mem0', 'graphiti'], owner: 'sarah', risk: 'tenant-scoped' },
  { id: 'skills', status: 'native', patterns: ['anthropic-skills', 'superpowers'], owner: 'sarah', risk: 'bounded' },
  { id: 'browser-execution', status: 'operator-ready', patterns: ['browser-use', 'playwright-mcp'], owner: 'automation', risk: 'approval-gated' },
  { id: 'agent-harness', status: 'native', patterns: ['harness-engineering', 'evidence-first'], owner: 'platform', risk: 'evidence-first' },
  { id: 'diagram-design', status: 'native-foundation', patterns: ['diagram-design', 'business-map'], owner: 'platform', risk: 'non-destructive' },
  { id: 'scientific-research', status: 'native-foundation', patterns: ['scientific-agent-skills', 'evidence-synthesis'], owner: 'sarah', risk: 'human-review' },
  { id: 'cybersecurity-review', status: 'native-foundation', patterns: ['anthropic-cybersecurity-skills', 'asvs'], owner: 'platform', risk: 'evidence-first' },
  { id: 'agent-context', status: 'native-foundation', patterns: ['open-viking', 'hierarchical-context'], owner: 'sarah', risk: 'tenant-scoped' },
  { id: 'durable-workflows', status: 'native-foundation', patterns: ['trigger.dev', 'n8n'], owner: 'automation', risk: 'idempotent' },
  { id: 'voice-realtime', status: 'native-foundation', patterns: ['pipecat', 'livekit-agents'], owner: 'meetings', risk: 'consent-required' },
  { id: 'meeting-intelligence', status: 'native', patterns: ['loqui'], owner: 'meetings', risk: 'evidence-first' },
  { id: 'creative-intelligence', status: 'native-foundation', patterns: ['logoskill'], owner: 'brand', risk: 'human-review' },
  { id: 'communication-quality', status: 'native-foundation', patterns: ['humanizer'], owner: 'content', risk: 'non-destructive' },
  { id: 'mcp', status: 'closed', patterns: ['model-context-protocol'], owner: 'platform', risk: 'operator-only' },
] as const

export function getAvenizeCapability(id: string): AvenizeCapability | undefined {
  return AVENIZE_CAPABILITIES.find(capability => capability.id === id)
}

export function capabilityStatusSummary(): Record<CapabilityStatus, number> {
  return AVENIZE_CAPABILITIES.reduce(
    (summary, capability) => {
      summary[capability.status] += 1
      return summary
    },
    { native: 0, 'native-foundation': 0, 'operator-ready': 0, closed: 0 } as Record<CapabilityStatus, number>,
  )
}
