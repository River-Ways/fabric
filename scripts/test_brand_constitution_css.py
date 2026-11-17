"""Regression tests for the Avenize brand gate's CSS declaration checks."""
from pathlib import Path
import unittest

from check_brand_constitution import last_css_declaration


ROOT = Path(__file__).resolve().parent.parent


class LastCssDeclarationTests(unittest.TestCase):
    def test_actual_homepage_primary_uses_lime_and_obsidian(self):
        css = (ROOT / "src/styles/avenize-homepage-excellence.css").read_text(encoding="utf-8")
        self.assertEqual(last_css_declaration(css, ".av-home-primary", "background"), "#C6F36A")
        self.assertEqual(last_css_declaration(css, ".av-home-primary", "color"), "#171D20")

    def test_actual_homepage_hover_uses_lime_hover(self):
        css = (ROOT / "src/styles/avenize-homepage-excellence.css").read_text(encoding="utf-8")
        self.assertEqual(last_css_declaration(css, ".av-home-primary:hover", "background"), "#D5FA8D")

    def test_responsive_hide_rule_does_not_erase_navigation_brand_colors(self):
        css = (ROOT / "src/styles/avenize-homepage-excellence.css").read_text(encoding="utf-8")
        self.assertEqual(last_css_declaration(css, ".av-home-nav__cta", "background"), "#C6F36A")
        self.assertEqual(last_css_declaration(css, ".av-home-nav__cta", "color"), "#171D20")


    def test_authenticated_app_dark_theme_overrides_scoped_light_defaults(self):
        css = (ROOT / "src/styles/avenize-brand-final.css").read_text(encoding="utf-8")
        selector = ':root:is(.dark,[data-theme="dark"],[data-color-scheme="dark"])[data-avenize-surface="app"]'
        self.assertIn(selector, css)
        for token in (
            "--av-text: #F4F6F1",
            "--av-surface: #171D20",
            "--av-surface-2: #20282B",
            "--av-action-text: #171D20",
        ):
            self.assertIn(token, css)
        self.assertIn("prefers-color-scheme: dark", css)

    def test_public_focus_states_use_electric_lime_not_retired_navy(self):
        css = (ROOT / "src/styles/avenize-design-refinement.css").read_text(encoding="utf-8")
        self.assertNotIn("#0b1f44", css.lower())
        self.assertIn("var(--av-accent, #C6F36A)", css)

    def test_static_marketing_uses_hanken_without_inter_fallback(self):
        css = (ROOT / "public/discovery.css").read_text(encoding="utf-8")
        self.assertIn('"Hanken Grotesk Variable"', css)
        self.assertNotRegex(css, r"\\bInter\\b")

    def test_later_matching_property_override_wins(self):
        css = ".av-home-primary{background:#C6F36A;color:#171D20}\n.av-home-primary{background:#D5FA8D;}"
        self.assertEqual(last_css_declaration(css, ".av-home-primary", "background"), "#D5FA8D")

    def test_grouped_selector_is_supported(self):
        css = ".av-home-primary,.av-home-secondary{color:#171D20;}"
        self.assertEqual(last_css_declaration(css, ".av-home-primary", "color"), "#171D20")

    def test_important_suffix_is_normalized(self):
        css = ".av-home-primary{background:#C6F36A !important;}"
        self.assertEqual(last_css_declaration(css, ".av-home-primary", "background"), "#C6F36A")

    def test_missing_property_returns_none(self):
        css = ".av-home-primary{display:flex;}"
        self.assertIsNone(last_css_declaration(css, ".av-home-primary", "background"))


if __name__ == "__main__":
    unittest.main()
