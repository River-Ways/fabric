export type WorkspaceBrandingInput = {
  businessId: string
  businessName: string
  website?: string | null
  phone?: string | null
  address?: string | null
  industry?: string | null
  teamSize?: string | null
  primaryColor: string
  accentColor: string
}

export function normalizeWebsite(value?: string | null): string | null {
  const trimmed = value?.trim() ?? ''
  if (!trimmed) return null
  const hasProtocol = trimmed.startsWith('http://') || trimmed.startsWith('https://')
  const candidate = hasProtocol ? trimmed : `https://${trimmed}`
  try {
    const url = new URL(candidate)
    return url.protocol === 'https:' || url.protocol === 'http:' ? url.toString() : null
  } catch {
    return null
  }
}

export function buildWorkspaceBrandingPayload(input: WorkspaceBrandingInput) {
  return {
    business_id: input.businessId,
    brand_name: input.businessName.trim(),
    website: normalizeWebsite(input.website),
    phone: input.phone?.trim() || null,
    address: input.address?.trim() || null,
    industry: input.industry || null,
    team_size: input.teamSize || null,
    primary_color: input.primaryColor,
    secondary_color: input.accentColor,
  }
}
