#!/usr/bin/env python3
"""Shows which Xcode / iOS SDK built an .ipa:  python3 scripts/check_ipa.py app.ipa

An Expo SDK 54 build of this app must show an iOS 26 SDK (iphoneos26.x).
An iOS 27 SDK build without a scene manifest will not open on iOS 27."""
import plistlib, re, sys, zipfile

if len(sys.argv) != 2:
    sys.exit(__doc__)
z = zipfile.ZipFile(sys.argv[1])
name = next(n for n in z.namelist() if re.fullmatch(r"Payload/[^/]+\.app/Info\.plist", n))
p = plistlib.loads(z.read(name))
for k in ("CFBundleIdentifier", "CFBundleShortVersionString", "CFBundleVersion",
          "DTXcode", "DTXcodeBuild", "DTSDKName", "MinimumOSVersion"):
    print(f"{k:28}{p.get(k)}")
scene = "UIApplicationSceneManifest" in p
print(f"{'Scene manifest':28}{'yes' if scene else 'no'}")
sdk = str(p.get("DTSDKName", ""))
if sdk.startswith("iphoneos26."):
    print("\nRESULT: iOS 26 SDK. Safe to ship.")
elif sdk.startswith("iphoneos27.") and not scene:
    print("\nRESULT: iOS 27 SDK with no scene manifest. This build will not open on iOS 27. Do not ship.")
    sys.exit(1)
else:
    print("\nRESULT: unexpected SDK. Do not ship until checked.")
    sys.exit(1)
