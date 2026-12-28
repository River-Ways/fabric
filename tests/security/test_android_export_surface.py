"""Constrain Android exported entrypoints to the documented launcher/deep links."""
import re
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ANDROID = "{http://schemas.android.com/apk/res/android}"


class AndroidExportSurfaceTests(unittest.TestCase):
    def test_only_main_activity_is_exported_and_only_for_launcher_and_avenize_links(self):
        manifest = ET.parse(ROOT / "android/app/src/main/AndroidManifest.xml").getroot()
        application = manifest.find("application")
        self.assertIsNotNone(application)

        exported_activities = [
            activity
            for activity in application.findall("activity")
            if activity.get(f"{ANDROID}exported") == "true"
        ]
        self.assertEqual(len(exported_activities), 1)
        activity = exported_activities[0]
        self.assertEqual(activity.get(f"{ANDROID}name"), ".MainActivity")

        filters = activity.findall("intent-filter")
        launcher_filters = [
            item for item in filters
            if any(action.get(f"{ANDROID}name") == "android.intent.action.MAIN" for action in item.findall("action"))
            and any(category.get(f"{ANDROID}name") == "android.intent.category.LAUNCHER" for category in item.findall("category"))
        ]
        self.assertEqual(len(launcher_filters), 1)

        view_filters = [
            item for item in filters
            if any(action.get(f"{ANDROID}name") == "android.intent.action.VIEW" for action in item.findall("action"))
        ]
        self.assertEqual(len(view_filters), 2)
        allowed = {("auth", "/callback"), ("checkout", "/return")}
        observed = set()
        for item in view_filters:
            categories = {category.get(f"{ANDROID}name") for category in item.findall("category")}
            self.assertIn("android.intent.category.DEFAULT", categories)
            self.assertIn("android.intent.category.BROWSABLE", categories)
            data = item.find("data")
            self.assertIsNotNone(data)
            self.assertEqual(data.get(f"{ANDROID}scheme"), "com.avenize.app")
            observed.add((data.get(f"{ANDROID}host"), data.get(f"{ANDROID}pathPrefix")))
        self.assertEqual(observed, allowed)

    def test_manifest_sdk_and_backup_match_native_security_baseline(self):
        manifest = ET.parse(ROOT / "android/app/src/main/AndroidManifest.xml").getroot()
        application = manifest.find("application")
        self.assertIsNotNone(application)
        sdk = manifest.find("uses-sdk")
        self.assertIsNotNone(sdk)

        variables = (ROOT / "android/variables.gradle").read_text()
        min_sdk = re.search(r"minSdkVersion\\s*=\\s*(\\d+)", variables)
        target_sdk = re.search(r"targetSdkVersion\\s*=\\s*(\\d+)", variables)
        self.assertIsNotNone(min_sdk)
        self.assertIsNotNone(target_sdk)
        self.assertEqual(sdk.get(f"{ANDROID}minSdkVersion"), min_sdk.group(1))
        self.assertEqual(sdk.get(f"{ANDROID}targetSdkVersion"), target_sdk.group(1))
        self.assertEqual(application.get(f"{ANDROID}allowBackup"), "false")
        self.assertEqual(application.get(f"{ANDROID}usesCleartextTraffic"), "false")

    def test_no_other_component_is_exported(self):
        manifest = ET.parse(ROOT / "android/app/src/main/AndroidManifest.xml").getroot()
        application = manifest.find("application")
        self.assertIsNotNone(application)
        for component_name in ("activity-alias", "service", "receiver", "provider"):
            for component in application.findall(component_name):
                if component.get(f"{ANDROID}exported") == "true":
                    self.assertEqual(
                        (component_name, component.get(f"{ANDROID}name")),
                        ("activity", ".MainActivity"),
                    )


if __name__ == "__main__":
    unittest.main()
