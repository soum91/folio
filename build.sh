#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
BUILD="${BUILD:-1}"
python3 scripts/filters.py
python3 scripts/version.py "$BUILD"
revision=c2ccda19ef13c993154e0c8456d4a75c64cdf49f
if [ ! -d Vendor/.git ]; then
  git init Vendor
  git -C Vendor remote add origin https://github.com/mozilla-mobile/firefox-ios.git
  git -C Vendor sparse-checkout set MozillaRustComponents
fi
git -C Vendor fetch --filter=blob:none --depth=1 origin "$revision"
git -C Vendor checkout --detach "$revision"
test -f Vendor/MozillaRustComponents/Package.swift
xcodegen generate
if [[ ${1:-} == ipa ]]; then
  xcodebuild -project Folio.xcodeproj -scheme Folio -configuration Release -destination generic/platform=iOS -derivedDataPath .build CODE_SIGNING_ALLOWED=NO CURRENT_PROJECT_VERSION="$BUILD" MARKETING_VERSION="1.0.$BUILD" build
  mkdir -p .build/Payload
  ditto .build/Build/Products/Release-iphoneos/Folio.app .build/Payload/Folio.app
  test -s .build/Payload/Folio.app/PlugIns/FolioSafari.appex/manifest.json
  bash scripts/stage-signatures.sh .build/Payload/Folio.app
  ditto -ck --keepParent .build/Payload Folio-unsigned.ipa
  bash scripts/verify-groups.sh Folio-unsigned.ipa
fi
