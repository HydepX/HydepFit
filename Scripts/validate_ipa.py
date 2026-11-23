"""Check the IPA contains a device executable, bundle metadata and offline resources."""
import plistlib
import sys
from zipfile import ZipFile

prefix = "Payload/HYDEPFitness.app/"
with ZipFile(sys.argv[1]) as package:
    assert package.testzip() is None
    assert all(name.startswith("Payload/") for name in package.namelist())
    info = plistlib.loads(package.read(prefix + "Info.plist"))
    assert info["CFBundleIdentifier"] == "com.hydepx.hydepfitness"
    assert "iPhoneOS" in info["CFBundleSupportedPlatforms"]
    binary = package.read(prefix + info["CFBundleExecutable"])
    assert binary[:4] in (b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe")
    assert package.getinfo(prefix + "Program.json").file_size > 0
    assert package.getinfo(prefix + "Rest.wav").file_size > 0
    assert sum(name.startswith(prefix + "Media/") and not name.endswith("/") for name in package.namelist()) == 37
print("IPA layout, device executable, bundle identifier and offline resources verified.")
