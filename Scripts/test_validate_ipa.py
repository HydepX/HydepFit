"""Run the shipping validator against IPA layouts made from the actual app resources."""
import plistlib
import subprocess
import sys
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
RESOURCES = ROOT / "Resources"
APP = "Payload/HYDEPFitness.app/"


class IPAMediaTests(unittest.TestCase):
    def validate(self, *, missing=None, extra=None):
        info = {
            "CFBundleIdentifier": "com.hydepx.hydepfitness",
            "CFBundleSupportedPlatforms": ["iPhoneOS"],
            "CFBundleExecutable": "HYDEPFitness",
            "CFBundleIcons": {"CFBundlePrimaryIcon": {
                "CFBundleIconName": "AppIcon", "CFBundleIconFiles": ["AppIcon60x60"],
            }},
        }
        with TemporaryDirectory() as work:
            path = Path(work) / "HYDEPFitness.ipa"
            with ZipFile(path, "w") as package:
                package.writestr(APP + "Info.plist", plistlib.dumps(info, fmt=plistlib.FMT_BINARY))
                # Only the Mach-O magic is consumed by this layout check.
                package.writestr(APP + "HYDEPFitness", b"\xcf\xfa\xed\xfe" + bytes(28))
                package.write(ROOT / "HYDEPFitness/Assets.xcassets/AppIcon.appiconset/AppIcon.png",
                              APP + "AppIcon60x60@2x.png")
                for name in ("Program.json", "Rest.wav"):
                    package.write(RESOURCES / name, APP + name)
                package.writestr(APP + "Media/", b"")
                for media in (RESOURCES / "Media").iterdir():
                    if media.is_file() and media.name != missing:
                        package.write(media, APP + "Media/" + media.name)
                if extra:
                    package.write(RESOURCES / "Media/H09.gif", APP + "Media/" + extra)
            return subprocess.run([sys.executable, str(ROOT / "Scripts/validate_ipa.py"), str(path)],
                                  cwd=work, capture_output=True, text=True)

    def test_complete(self):
        result = self.validate()
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_missing(self):
        result = self.validate(missing="M26.gif")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("M26.gif", result.stderr)

    def test_unexpected(self):
        result = self.validate(extra="Unused.gif")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Unused.gif", result.stderr)

    def test_same_count_wrong_filename(self):
        result = self.validate(missing="H09.gif", extra="Wrong.gif")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("H09.gif", result.stderr)
        self.assertIn("Wrong.gif", result.stderr)


if __name__ == "__main__":
    unittest.main()
