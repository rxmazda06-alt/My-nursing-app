#!/usr/bin/env bash
# Prepares iOS 1.2.1 on the branch that shipped 1.2.0 (release/1.2.0-content).
# Run from the repo root:   bash scripts/fix-ios-121.sh
#
# What it changes, and nothing else:
#   eas.json        production iOS image -> "sdk-54" (Xcode 26, iOS 26 SDK)
#   app.json        version -> 1.2.1
#   Info.plist      CFBundleShortVersionString -> 1.2.1
#   project.pbxproj MARKETING_VERSION -> 1.2.1
# Then it runs the launch guard, commits, and backs the branch up to GitHub
# as release/1.2.1. It does not build, submit or publish anything.
set -euo pipefail
VERSION="1.2.1"
INFO="ios/NCLEXClinicalTrainer/Info.plist"
PBX="ios/NCLEXClinicalTrainer.xcodeproj/project.pbxproj"

[ -f eas.json ] && [ -f app.json ] && [ -f "$INFO" ] || { echo "STOP: run this from the repo root."; exit 2; }
echo "Branch: $(git rev-parse --abbrev-ref HEAD)   app.json version now: $(node -p "require('./app.json').expo.version")"

# 1. Nothing else may ride along in 1.2.1 (deep-link work, App.js edits, etc.)
ALLOWED="^(eas\.json|app\.json|$INFO|$PBX|scripts/ios-launch-guard\.js|scripts/check_ipa\.py|scripts/fix-ios-121\.sh)$"
EXTRA=$(git status --porcelain --untracked-files=no | cut -c4- | grep -Ev "$ALLOWED" || true)
if [ -n "$EXTRA" ]; then
  echo "STOP: these files have uncommitted changes that must not ship in 1.2.1:"
  echo "$EXTRA"
  echo "Set them aside, then run this script again:   git stash push -- <each file above>"
  exit 1
fi

# 2. project.pbxproj may only differ by version lines; anything else is restored (backup kept)
if ! git diff --quiet -- "$PBX"; then
  OTHER=$(git diff -U0 -- "$PBX" | grep -E '^[+-]' | grep -Ev '^(\+\+\+|---) ' \
          | grep -Ev '^[+-][[:space:]]*(MARKETING_VERSION|CURRENT_PROJECT_VERSION) = [0-9.]+;$' || true)
  if [ -n "$OTHER" ]; then
    git diff -- "$PBX" > /tmp/pbxproj-before-121.patch
    git checkout HEAD -- "$PBX"
    echo "NOTE: project.pbxproj had non-version edits; restored it. Backup: /tmp/pbxproj-before-121.patch"
  fi
fi

# 3. Apply the four edits
python3 - "$VERSION" "$INFO" "$PBX" <<'PY'
import json, re, sys
version, info, pbx = sys.argv[1:4]

def is_x27(img):
    return img == "latest" or bool(re.fullmatch(r"sdk-(5[89]|[6-9]\d)", img)) or "xcode-27" in img

eas = json.load(open("eas.json"))
for name, prof in eas.get("build", {}).items():
    img = (prof.get("ios") or {}).get("image")
    if name == "production" or (img and is_x27(img)):
        prof.setdefault("ios", {})["image"] = "sdk-54"
open("eas.json", "w").write(json.dumps(eas, indent=2) + "\n")

s = open("app.json").read()
s, n = re.subn(r'("expo"\s*:\s*\{[\s\S]*?"version"\s*:\s*)"[^"]*"', r'\g<1>"%s"' % version, s, count=1)
assert n == 1, "could not find expo.version in app.json"
open("app.json", "w").write(s)

s = open(info).read()
s, n = re.subn(r'(<key>CFBundleShortVersionString</key>\s*<string>)[^<]*(</string>)', r'\g<1>%s\g<2>' % version, s, count=1)
assert n == 1, "could not find CFBundleShortVersionString in Info.plist"
open(info, "w").write(s)

s = open(pbx).read()
s = re.sub(r'MARKETING_VERSION = [0-9.]+;', 'MARKETING_VERSION = %s;' % version, s)
open(pbx, "w").write(s)
print("Edits applied.")
PY

# 4. The guard must pass
node scripts/ios-launch-guard.js

# 5. Commit only these files
git add eas.json app.json "$INFO" "$PBX" scripts/ios-launch-guard.js scripts/check_ipa.py scripts/fix-ios-121.sh
if git diff --cached --quiet; then
  echo "Nothing new to commit (already applied)."
else
  git commit -q -m "fix(ios): $VERSION - build with Xcode 26 (sdk-54 image) so the app opens on iOS 27"
  echo "Committed: $(git log -1 --format='%h %s')"
fi

# 6. Back the branch up to GitHub (the 1.2.0 code was never pushed)
if [ "${NO_PUSH:-0}" != "1" ]; then
  git push -u origin HEAD:refs/heads/release/$VERSION || echo "WARNING: push failed. The build can still run; send Claude the error."
fi

echo
echo "DONE. Next command (iOS build, Xcode 26):"
echo "  npx eas-cli@latest build --platform ios --profile production --clear-cache --message \"$VERSION iOS 27 launch fix\""
