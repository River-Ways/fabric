# Avenize Brand Mark System

**Status:** Layered geometric mark refinement  
**Palette:** Obsidian + Electric Lime  
**Scope:** Canonical mark, favicon, and identity tokens

## Creative direction

The mark returns to the compact, stacked geometric symbol the founder selected in the colour mockup. The refinement makes the layered planes and central lime bridge more consistent, balanced, and recognisable at small sizes without forcing the silhouette into a literal letter A.

- The stacked planes represent connected business functions working as one system.
- The offset layers create a distinctive silhouette that remains identifiable without the wordmark.
- The Electric Lime middle plane acts as the signature bridge between the porcelain layers.
- The mark must stay legible at favicon scale and in monochrome; visual inspection is still required before final approval.

This is an implementation of the selected creative direction, not a claim of trademark uniqueness. A formal visual review and trademark clearance are still required before treating the identity as legally cleared or permanently final.

## Palette tokens

| Token | Value | Intended use |
|---|---|---|
| `--av-brand-obsidian` | `#111410` | Primary dark identity |
| `--av-brand-graphite` | `#242820` | Elevated dark surfaces |
| `--av-brand-lime` | `#D8F45B` | Signature accent and mark detail |
| `--av-brand-porcelain` | `#F5F5F0` | Light backgrounds and inverse mark |
| `--av-brand-sage` | `#74796F` | Decorative/secondary use only; not normal-size text on porcelain |
| `--av-brand-text-light` | `#20241D` | Primary text on light surfaces |
| `--av-brand-text-secondary-light` | `#555B50` | Secondary text on light surfaces |
| `--av-brand-text-dark` | `#F5F5F0` | Primary text on dark surfaces |
| `--av-brand-text-secondary-dark` | `#C2C8BA` | Secondary text on dark surfaces |

These brand tokens do not replace semantic success, warning, danger, information, or module-specific colors.

## Logo variants

- **Brand:** Obsidian geometry with Electric Lime detail on light backgrounds.
- **Inverse:** Porcelain geometry with Electric Lime detail on dark backgrounds.
- **Mono:** `currentColor`, for constrained one-colour uses.
- **Favicon/app icon:** Obsidian rounded square with Porcelain geometry and Electric Lime details.
- **Open Graph preview tile:** When the canonical mark is placed on a Porcelain tile, recolor its main silhouette to Obsidian while retaining the Electric Lime bridge; do not use the Porcelain-on-Porcelain inverse variant.

## Accessibility and contrast

- Normal text must meet WCAG AA contrast of at least 4.5:1.
- Large text must meet at least 3:1.
- Meaningful UI boundaries, states, and focus indicators must meet the applicable 3:1 non-text contrast requirement.
- Do not use Electric Lime text on Porcelain for normal copy; pair the lime accent with Obsidian text for filled controls.
- Do not use Sage as normal-size text on Porcelain; its contrast is approximately 4.08:1. Use `#555B50` instead (approximately 6.40:1).
- Never communicate status by color alone. Pair status color with text, iconography, or another visible cue.

Reference contrast ratios calculated from the specified sRGB values (rounded): Obsidian on Porcelain **16.97:1**; Graphite on Porcelain **13.72:1**; Electric Lime on Obsidian **15.04:1**; dark secondary text on Obsidian **10.84:1**. Electric Lime on Porcelain is only **1.13:1** and must not be used as a foreground on that background.
- Focus indicators must be visible in both light and dark modes.
- Respect `prefers-reduced-motion`; logo animation is optional, subtle, and never required for recognition.

## Application rules

- Use the canonical `AvenizeMark` component or canonical vector assets. Do not recreate the mark using ad-hoc CSS, text, or icon-library geometry.
- Preserve a clear-space margin of at least one-quarter of the mark's displayed width.
- Do not stretch, rotate, outline, add gradients, or place the mark on low-contrast backgrounds.
- Use brand/inverse/mono variants according to background; do not rely on automatic color inference.
- Customer logos stored in `branding.logo_url` are customer identity and must never be replaced by the Avenize mark.
- This change does not authorize replacing semantic colors or recoloring every product module.

## Verification checklist

Review the mark at 16, 24, 32, 48, 128, 180, 192, 512, and 1024 px; verify light, dark, and monochrome use; check login, navigation, favicon, Apple touch icon, 192/512 PWA raster fallbacks, social metadata, PWA/mobile assets, and marketing surfaces. The asset generator defines these raster outputs and browser/PWA metadata now references the generated Apple touch and 192/512 PNG files. The design-stack gate must block approval until those PNGs are generated, committed, and visually inspected. Verify trademark similarity before final identity sign-off.
