#!/bin/bash
# Preserve capabilities as input for an iOS re-signer. These ad hoc signatures
# are not provisioning profiles and do not authorize installation.
set -euo pipefail
app="$1"
extension="$app/PlugIns/FolioSafari.appex"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
group="$(/usr/libexec/PlistBuddy -c 'Print :SharedGroup' "$app/Info.plist")"
[[ "$group" == group.app.folio.safari ]]
[[ "$(/usr/libexec/PlistBuddy -c 'Print :SharedGroup' "$extension/Info.plist")" == "$group" ]]
python3 - "$group" "$work/group.plist" <<'PY'
import plistlib,sys
with open("Shared.entitlements","rb") as f:
    entitlements=plistlib.load(f)
assert entitlements=={"com.apple.security.application-groups":["group.$(FOLIO_ID)"]}
with open(sys.argv[2],"wb") as f:
    plistlib.dump({"com.apple.security.application-groups":[sys.argv[1]]},f)
PY
for target in "$extension" "$app"; do
  for framework in "$target"/Frameworks/*.framework "$target"/Frameworks/*.dylib; do
    if [[ -e "$framework" ]]; then
      codesign --force --sign - --timestamp=none "$framework"
    fi
  done
  codesign --force --sign - --timestamp=none --generate-entitlement-der --entitlements "$work/group.plist" "$target"
done
