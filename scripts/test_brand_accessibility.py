"""Unit tests for the Avenize brand accessibility gate."""
import unittest
from check_brand_accessibility import CONTRAST_PAIRS, MINIMUM_CONTRAST, check_contrast, check_source_contracts, contrast_ratio, relative_luminance

class ContrastMathTests(unittest.TestCase):
    def test_black_and_white_have_maximum_contrast(self):
        self.assertAlmostEqual(contrast_ratio("#000000", "#FFFFFF"), 21.0, places=5)

    def test_contrast_is_order_independent(self):
        self.assertAlmostEqual(contrast_ratio("#08070C", "#C9FA00"), contrast_ratio("#C9FA00", "#08070C"), places=8)

    def test_invalid_hex_is_rejected(self):
        with self.assertRaises(ValueError):
            relative_luminance("#fff")

    def test_every_canonical_text_pair_meets_wcag_aa(self):
        self.assertEqual(check_contrast(), [])
        self.assertTrue(all(contrast_ratio(fg, bg) >= MINIMUM_CONTRAST for _, fg, bg in CONTRAST_PAIRS))

    def test_muted_light_text_pair_is_not_accidentally_weakened(self):
        self.assertGreaterEqual(contrast_ratio("#68716C", "#F5F5F0"), MINIMUM_CONTRAST)

    def test_branding_follows_active_business_and_saves_latest_snapshot(self):
        self.assertEqual(check_source_contracts(), [])

if __name__ == "__main__":
    unittest.main()
