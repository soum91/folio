#!/bin/bash
set -euo pipefail
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
ditto -x -k "$1" "$work"
app="$work/Payload/Folio.app"
for target in "$app" "$app/PlugIns/FolioSafari.appex"; do
  codesign --verify --strict "$target"
  codesign --display --xml --entitlements - "$target" > "$work/signature.plist"
  python3 - "$work/signature.plist" "$target/Info.plist" <<'PY'
import plistlib,sys
with open(sys.argv[1],"rb") as f:
    groups=plistlib.load(f)["com.apple.security.application-groups"]
with open(sys.argv[2],"rb") as f:
    info=plistlib.load(f)
assert groups == [info["SharedGroup"]] == ["group.app.folio.safari"]
print("Verified packaged entitlement",info["CFBundleIdentifier"],groups[0])
PY
done
