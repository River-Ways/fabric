export type BusinessBrandingInput = {
  brand_name: string | null
  tagline: string | null
  custom_name: string | null
  custom_tagline: string | null
  logo_url: string | null
  favicon_url: string | null
  og_image_url: string | null
  primary_color: string
  accent_color: string
  font_family: string
  button_style: string
  website: string | null
  phone: string | null
  email: string | null
  address: string | null
  social_links: { linkedin?: string; twitter?: string; facebook?: string; instagram?: string; youtube?: string }
}

export function toBusinessBrandingPayload(
  businessId: string,
  branding: BusinessBrandingInput,
  updatedAt = new Date().toISOString(),
) {
  return {
    business_id: businessId,
    brand_name: branding.custom_name || branding.brand_name,
    tagline: branding.custom_tagline || branding.tagline,
    logo_url: branding.logo_url,
    favicon_url: branding.favicon_url,
    og_image_url: branding.og_image_url,
    primary_color: branding.primary_color,
    secondary_color: branding.accent_color,
    heading_font: branding.font_family === 'default' ? null : branding.font_family,
    button_style: branding.button_style,
    website: branding.website,
    phone: branding.phone,
    email: branding.email,
    address: branding.address,
    social_links: branding.social_links,
    updated_at: updatedAt,
  }
}
