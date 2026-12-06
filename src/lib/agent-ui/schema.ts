export type AgentSurfaceNode =
  | { type: 'text'; id: string; text: string; tone?: 'default' | 'muted' | 'success' | 'warning' }
  | { type: 'metric'; id: string; label: string; value: string; detail?: string }
  | { type: 'action'; id: string; label: string; actionId: string; variant?: 'primary' | 'secondary' }

export type AgentSurface = {
  version: 1
  title: string
  description?: string
  nodes: AgentSurfaceNode[]
}

const isRecord = (value: unknown): value is Record<string, unknown> =>
  typeof value === 'object' && value !== null && !Array.isArray(value)

const safeText = (value: unknown, max = 240): value is string =>
  typeof value === 'string' && value.trim().length > 0 && value.length <= max

export function parseAgentSurface(input: unknown): AgentSurface | null {
  if (!isRecord(input) || input.version !== 1 || !safeText(input.title, 100) ||
      !Array.isArray(input.nodes) || input.nodes.length > 24) return null

  const ids = new Set<string>()
  const nodes: AgentSurfaceNode[] = []
  for (const raw of input.nodes) {
    if (!isRecord(raw) || !safeText(raw.id, 64) || ids.has(raw.id) || !safeText(raw.type, 16)) return null
    ids.add(raw.id)
    if (raw.type === 'text') {
      if (!safeText(raw.text)) return null
      const tone = raw.tone
      if (tone !== undefined && !['default', 'muted', 'success', 'warning'].includes(String(tone))) return null
      nodes.push({ type: 'text', id: raw.id, text: raw.text, ...(tone ? { tone: tone as 'default' | 'muted' | 'success' | 'warning' } : {}) })
    } else if (raw.type === 'metric') {
      if (!safeText(raw.label, 80) || !safeText(raw.value, 80) || (raw.detail !== undefined && !safeText(raw.detail, 120))) return null
      nodes.push({ type: 'metric', id: raw.id, label: raw.label, value: raw.value, ...(raw.detail ? { detail: raw.detail as string } : {}) })
    } else if (raw.type === 'action') {
      if (!safeText(raw.label, 80) || !safeText(raw.actionId, 64)) return null
      const variant = raw.variant
      if (variant !== undefined && variant !== 'primary' && variant !== 'secondary') return null
      nodes.push({ type: 'action', id: raw.id, label: raw.label, actionId: raw.actionId, ...(variant ? { variant } : {}) })
    } else return null
  }

  if (input.description !== undefined && !safeText(input.description, 240)) return null
  return { version: 1, title: input.title, ...(input.description ? { description: input.description as string } : {}), nodes }
}
