//! Semantic palette for the native Avenize desktop workspace.
//!
//! This preserves the Obsidian + Electric Lime shell while replacing scattered
//! hexadecimal literals with named roles. Keep these values aligned with the
//! shared Avenize brand tokens; test text contrast whenever a value changes.

pub const PAGE_BACKGROUND: u32 = 0x101512;
pub const TEXT_PRIMARY: u32 = 0xF1F5F1;
pub const NAV_SURFACE: u32 = 0x171F1A;
pub const BRAND_ACCENT: u32 = 0xD7FB69;
pub const TEXT_SECONDARY: u32 = 0x9AA79E;
pub const TEXT_MUTED: u32 = 0x7F8D83;
pub const SURFACE_HOVER: u32 = 0x253229;
pub const SURFACE_PANEL: u32 = 0x19221C;
pub const NAV_SELECTED: u32 = 0x29372B;
pub const NAV_TEXT: u32 = 0xB6C0B8;
pub const TEXT_ON_SURFACE: u32 = 0xD5DDD7;

#[cfg(test)]
mod tests {
    use super::*;

    fn linear_channel(channel: u32) -> f64 {
        let srgb = channel as f64 / 255.0;
        if srgb <= 0.04045 {
            srgb / 12.92
        } else {
            ((srgb + 0.055) / 1.055).powf(2.4)
        }
    }

    fn relative_luminance(color: u32) -> f64 {
        let red = linear_channel((color >> 16) & 0xff);
        let green = linear_channel((color >> 8) & 0xff);
        let blue = linear_channel(color & 0xff);
        0.2126 * red + 0.7152 * green + 0.0722 * blue
    }

    fn contrast_ratio(foreground: u32, background: u32) -> f64 {
        let foreground = relative_luminance(foreground);
        let background = relative_luminance(background);
        (foreground.max(background) + 0.05) / (foreground.min(background) + 0.05)
    }

    #[test]
    fn primary_text_meets_wcag_aaa_on_the_page() {
        assert!(contrast_ratio(TEXT_PRIMARY, PAGE_BACKGROUND) >= 7.0);
    }

    #[test]
    fn secondary_and_muted_text_meet_wcag_aa_on_surfaces() {
        assert!(contrast_ratio(TEXT_SECONDARY, SURFACE_PANEL) >= 4.5);
        assert!(contrast_ratio(TEXT_MUTED, PAGE_BACKGROUND) >= 4.5);
        assert!(contrast_ratio(TEXT_MUTED, SURFACE_PANEL) >= 4.5);
        assert!(contrast_ratio(NAV_TEXT, NAV_SURFACE) >= 4.5);
        assert!(contrast_ratio(TEXT_ON_SURFACE, SURFACE_PANEL) >= 4.5);
    }

    #[test]
    fn electric_lime_focus_and_selection_states_remain_visible() {
        assert!(contrast_ratio(BRAND_ACCENT, NAV_SURFACE) >= 3.0);
        assert!(contrast_ratio(BRAND_ACCENT, NAV_SELECTED) >= 3.0);
    }
}
