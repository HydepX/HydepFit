"""Check the IPA contains a device executable, bundle metadata and offline resources."""
import json
import plistlib
import sys
from collections import Counter
from pathlib import Path
from zipfile import ZipFile

prefix = "Payload/HYDEPFitness.app/"
with ZipFile(sys.argv[1]) as package:
    assert package.testzip() is None
    assert all(name.startswith("Payload/") for name in package.namelist())
    info = plistlib.loads(package.read(prefix + "Info.plist"))
    assert info["CFBundleIdentifier"] == "com.hydepx.hydepfitness"
    assert "iPhoneOS" in info["CFBundleSupportedPlatforms"]
    icon = info["CFBundleIcons"]["CFBundlePrimaryIcon"]
    assert icon["CFBundleIconName"] == "AppIcon"
    assert any(
        name.startswith(prefix + basename) and name.endswith(".png")
        for basename in icon["CFBundleIconFiles"]
        for name in package.namelist()
    )
    binary = package.read(prefix + info["CFBundleExecutable"])
    assert binary[:4] in (b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe")
    assert package.getinfo(prefix + "Program.json").file_size > 0
    assert package.getinfo(prefix + "Rest.wav").file_size > 0

    manifest = Path(__file__).resolve().parents[1] / "Resources" / "Program.json"
    exercises = json.loads(manifest.read_text(encoding="utf-8"))["exercises"]
    expected = Counter({exercise["media"] for exercise in exercises if exercise["media"]})
    media = prefix + "Media/"
    actual = Counter(entry.filename[len(media):] for entry in package.infolist()
                     if entry.filename.startswith(media) and not entry.is_dir())
    assert actual == expected, (
        f"IPA media mismatch: missing {sorted(expected - actual)}, "
        f"unexpected or duplicate {sorted(actual - expected)}"
    )
print("IPA layout, device executable, bundle identifier, Home Screen icon and offline resources verified.")
