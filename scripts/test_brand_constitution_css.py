"""Regression tests for the Avenize brand gate's CSS declaration checks."""
from pathlib import Path
import unittest

from check_brand_constitution import last_css_declaration


ROOT = Path(__file__).resolve().parent.parent


class LastCssDeclarationTests(unittest.TestCase):
    def test_actual_homepage_primary_uses_lime_and_obsidian(self):
        css = (ROOT / "src/styles/avenize-homepage-excellence.css").read_text(encoding="utf-8")
        self.assertEqual(last_css_declaration(css, ".av-home-primary", "background"), "#C9FA00")
        self.assertEqual(last_css_declaration(css, ".av-home-primary", "color"), "#08070C")

    def test_actual_homepage_hover_uses_lime_hover(self):
        css = (ROOT / "src/styles/avenize-homepage-excellence.css").read_text(encoding="utf-8")
        self.assertEqual(last_css_declaration(css, ".av-home-primary:hover", "background"), "#D7FF45")

    def test_responsive_hide_rule_does_not_erase_navigation_brand_colors(self):
        css = (ROOT / "src/styles/avenize-homepage-excellence.css").read_text(encoding="utf-8")
        self.assertEqual(last_css_declaration(css, ".av-home-nav__cta", "background"), "#C9FA00")
        self.assertEqual(last_css_declaration(css, ".av-home-nav__cta", "color"), "#08070C")


    def test_authenticated_app_dark_theme_overrides_scoped_light_defaults(self):
        css = (ROOT / "src/styles/avenize-brand-final.css").read_text(encoding="utf-8")
        selector = ':root:is(.dark,[data-theme="dark"],[data-color-scheme="dark"])[data-avenize-surface="app"]'
        self.assertIn(selector, css)
        for token in (
            "--av-text: #F5F5F0",
            "--av-surface: #08070C",
            "--av-surface-2: #1B1920",
            "--av-action-text: #08070C",
        ):
            self.assertIn(token, css)
        self.assertIn("prefers-color-scheme: dark", css)

    def test_public_focus_states_use_electric_lime_not_retired_navy(self):
        css = (ROOT / "src/styles/avenize-design-refinement.css").read_text(encoding="utf-8")
        self.assertNotIn("#0b1f44", css.lower())
        self.assertIn("var(--av-accent, #C9FA00)", css)

    def test_static_marketing_uses_hanken_without_inter_fallback(self):
        css = (ROOT / "public/discovery.css").read_text(encoding="utf-8")
        self.assertIn('"Hanken Grotesk Variable"', css)
        self.assertNotRegex(css, r"\bInter\b")

    def test_later_matching_property_override_wins(self):
        css = ".av-home-primary{background:#C9FA00;color:#08070C}\n.av-home-primary{background:#D7FF45;}"
        self.assertEqual(last_css_declaration(css, ".av-home-primary", "background"), "#D7FF45")

    def test_grouped_selector_is_supported(self):
        css = ".av-home-primary,.av-home-secondary{color:#08070C;}"
        self.assertEqual(last_css_declaration(css, ".av-home-primary", "color"), "#08070C")

    def test_important_suffix_is_normalized(self):
        css = ".av-home-primary{background:#C9FA00 !important;}"
        self.assertEqual(last_css_declaration(css, ".av-home-primary", "background"), "#C9FA00")

    def test_missing_property_returns_none(self):
        css = ".av-home-primary{display:flex;}"
        self.assertIsNone(last_css_declaration(css, ".av-home-primary", "background"))


if __name__ == "__main__":
    unittest.main()


class CanonicalBrandIdentityTests(unittest.TestCase):
    def test_design_constitution_matches_final_brand_law(self):
        doc = (ROOT / "docs/constitution/AVENIZE_DESIGN_CONSTITUTION.md").read_text(encoding="utf-8")
        self.assertIn("Business, in sync.", doc)
        self.assertIn("#08070C", doc)
        self.assertIn("#C9FA00", doc)
        self.assertIn("#F5F5F0", doc)
        self.assertNotIn("The Avenue for Business", doc)
        self.assertNotIn("#171D20", doc)
        self.assertNotIn("#C6F36A", doc)

        guide = (ROOT / "Avenize-Brand-Guidelines.md").read_text(encoding="utf-8")
        self.assertIn("Business, in sync.", guide)
        self.assertIn("#08070C", guide)
        self.assertIn("#C9FA00", guide)
        self.assertIn("#F5F5F0", guide)
        self.assertIn("Primary dark lockup", guide)
        self.assertIn("Soft White wordmark", guide)
        self.assertNotIn("The Avenue for Business", guide)
        self.assertNotIn("#111111", guide)

    def test_runtime_uses_semantic_obsidian_and_lime_tokens_with_legacy_aliases(self):
        foundation = (ROOT / "src/styles/avenize-design-constitution.css").read_text(encoding="utf-8")
        brand = (ROOT / "src/styles/avenize-brand.css").read_text(encoding="utf-8")
        self.assertIn("--av-brand-obsidian: #08070C", foundation)
        self.assertIn("--av-brand-lime: #C9FA00", foundation)
        self.assertIn("--av-brand-navy: var(--av-brand-obsidian)", foundation)
        self.assertIn("--av-brand-gold: var(--av-brand-lime)", foundation)
        self.assertIn("--av-primary:var(--av-brand-obsidian)", brand)
        self.assertIn("--av-accent:var(--av-brand-lime)", brand)
