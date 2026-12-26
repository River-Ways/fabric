"""Regression tests for narrow historical secret-scan fixture classification."""
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))

from security_launch_audit import is_known_synthetic_history_example  # noqa: E402


def test_exact_historical_tesseract_scanner_fixture_is_classified():
    # Assemble the synthetic pattern so the audit does not mistake its own
    # negative-control fixture for a credential candidate in Git history.
    line = 'regexes = ["[' + 'A' + ']KI' + 'A' + '[' + 'T' + ']YCACAMLQCQAUEBR"]'
    assert is_known_synthetic_history_example(".gitleaks.toml", "AWS-access-key", line)


def test_legacy_historical_tesseract_fixture_variant_is_classified():
    line = 'regexes = ["' + 'AKIA' + 'TYCACAMLQCQAUEBR"]'
    assert is_known_synthetic_history_example(".gitleaks.toml", "AWS-access-key", line)


def test_same_fixture_marker_is_not_allowed_in_another_file():
    line = 'regexes = ["[' + 'A' + ']KI' + 'A' + '[' + 'T' + ']YCACAMLQCQAUEBR"]'
    assert not is_known_synthetic_history_example("app.py", "AWS-access-key", line)
    legacy_line = 'regexes = ["' + 'AKIA' + 'TYCACAMLQCQAUEBR"]'
    assert not is_known_synthetic_history_example("app.py", "AWS-access-key", legacy_line)


def test_other_aws_candidates_in_gitleaks_config_are_not_allowed():
    line = 'example = "' + 'AKI' + 'A' + '1234567890ABCDEF"'
    assert not is_known_synthetic_history_example(".gitleaks.toml", "AWS-access-key", line)


def test_exact_historical_self_test_token_is_classified_only_in_scanner_source():
    line = "example = '" + 'AKIA' + 'TYCACAMLQCQAUEBR' + "'"
    assert is_known_synthetic_history_example("scripts/security_launch_audit.py", "AWS-access-key", line)
    assert not is_known_synthetic_history_example("app.py", "AWS-access-key", line)




def test_edge_function_json_request_bodies_use_strict_allowlists():
    from security_launch_audit import edge_request_validation_audit
    ok, evidence = edge_request_validation_audit(__import__('security_launch_audit').tracked_files())
    assert ok, evidence

if __name__ == "__main__":
    test_exact_historical_tesseract_scanner_fixture_is_classified()
    test_same_fixture_marker_is_not_allowed_in_another_file()
    test_other_aws_candidates_in_gitleaks_config_are_not_allowed()
    test_exact_historical_self_test_token_is_classified_only_in_scanner_source()
    test_edge_function_json_request_bodies_use_strict_allowlists()
    print("4 security audit regression tests passed")
