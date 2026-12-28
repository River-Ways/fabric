from __future__ import annotations

import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts" / "security"))
import audit_android_manifest as AUDIT  # noqa: E402

ANDROID = AUDIT.ANDROID
MANIFEST = ROOT / "android" / "app" / "src" / "main" / "AndroidManifest.xml"


class AndroidManifestSecurityTests(unittest.TestCase):
    def audit_mutation(self, mutate) -> list[str]:
        tree = ET.parse(MANIFEST)
        mutate(tree.getroot())
        ET.register_namespace("android", "http://schemas.android.com/apk/res/android")
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "AndroidManifest.xml"
            tree.write(path, encoding="utf-8", xml_declaration=True)
            return AUDIT.audit_manifest(path)

    def test_current_manifest_has_only_reviewed_exported_launcher(self) -> None:
        self.assertEqual(AUDIT.audit_manifest(MANIFEST), [])

    def test_additional_exported_service_is_rejected(self) -> None:
        def mutate(root):
            app = root.find("application")
            ET.SubElement(app, "service", {
                ANDROID + "name": ".PrivilegedService",
                ANDROID + "exported": "true",
            })
        issues = self.audit_mutation(mutate)
        self.assertTrue(any("Exactly one component may be exported" in issue for issue in issues))
        self.assertTrue(any("<service>" in issue for issue in issues))

    def test_wildcard_deep_link_host_is_rejected(self) -> None:
        def mutate(root):
            for item in root.findall(".//data"):
                if item.get(ANDROID + "host") == "auth":
                    item.set(ANDROID + "host", "*")
        issues = self.audit_mutation(mutate)
        self.assertTrue(any("Deep links must be limited" in issue for issue in issues))

    def test_unreviewed_deep_link_uri_attribute_is_rejected(self) -> None:
        def mutate(root):
            for item in root.findall(".//data"):
                if item.get(ANDROID + "host") == "auth":
                    item.set(ANDROID + "pathPattern", "/.*")
        issues = self.audit_mutation(mutate)
        self.assertTrue(any("only explicit scheme, host, and pathPrefix" in issue for issue in issues))

    def test_exported_file_provider_is_rejected(self) -> None:
        def mutate(root):
            provider = root.find(".//provider")
            provider.set(ANDROID + "exported", "true")
        issues = self.audit_mutation(mutate)
        self.assertTrue(any("must explicitly set android:exported=\"false\"" in issue for issue in issues))
        self.assertTrue(any("Exactly one component may be exported" in issue for issue in issues))

    def test_external_entity_manifest_is_rejected(self) -> None:
        malicious = """<?xml version="1.0"?>
<!DOCTYPE manifest [<!ENTITY xxe SYSTEM "file:///etc/passwd">]>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
  <application android:label="&xxe;" />
</manifest>
"""
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "AndroidManifest.xml"
            path.write_text(malicious, encoding="utf-8")
            issues = AUDIT.audit_manifest(path)
        self.assertTrue(issues, "The hardened XML parser must reject DTD/entity-bearing manifests.")

    def test_cleartext_network_traffic_is_rejected(self) -> None:
        def mutate(root):
            root.find("application").set(ANDROID + "usesCleartextTraffic", "true")
        issues = self.audit_mutation(mutate)
        self.assertTrue(any("Cleartext network traffic" in issue for issue in issues))


if __name__ == "__main__":
    unittest.main(verbosity=2)
