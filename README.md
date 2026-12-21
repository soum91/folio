# Folio for iPhone and iPad

A standalone iOS 16.1+ SwiftUI host and Safari Web Extension. Download the current re-signable IPA from [Releases](https://github.com/soum91/folio/releases/latest).

## Run

1. On a Mac with current Xcode and Git, install XcodeGen with `brew install xcodegen`. Run `bash build.sh` and open Folio.xcodeproj. The script checks out MozillaRustComponents from a pinned Firefox iOS revision. Swift Package Manager downloads the binary using Mozilla’s checksum. Use a recent Xcode release that supports the pinned Swift package.
2. Set FOLIO_ID to a unique reverse-DNS identifier in project build settings. Use the same Apple team for both targets. Provision the same App Group on both targets. iOS also uses the App Group for Keychain access. If the group is missing, use the device picker and inbox in Folio. The extension cannot exchange tabs without shared storage.
3. Sign in with email in Folio. The app uses the public Firefox Sync client referenced by Mozilla in [bug 2072443](https://bugzilla.mozilla.org/show_bug.cgi?id=2072443#c9). This is an unsupported third-party integration. Mozilla may show Firefox during authorization. The device name is Safari · Folio. The WebChannel accepts the OAuth code and state from the main accounts.firefox.com frame. Mozilla Application Services handles PKCE, scoped keys and token exchange.
4. Build and run Folio on iPhone. Enable Folio under Settings → Apps → Safari → Extensions (Settings → Safari on older versions). Grant site access as needed. Open a web page and select Folio in Safari's page menu.
5. For a re-signable build run `bash build.sh ipa`. The IPA carries ad hoc signatures to preserve both App Group declarations and requires signing both targets with matching entitlements before installation.

## Controls and limits

- Block ads toggles 47,831 network rules plus 13,072 generic CSS selectors adapted from EasyList. Reload after changing it. Main frame navigation is excluded. Only plain ad domains and simple generic ID/class selectors are imported. Site exceptions, scriptlets and automatic updates are unsupported. Disable blocking and reload if a site breaks. See Filters/NOTICE.txt for CC BY-SA credits.
- Auto-read is on by default for news. It detects subscription gates and tries to reveal loaded paragraphs or read article text embedded in the page. When that fails, it checks Unpaywall for eligible papers if configured and opens Archive.ph for ordinary public articles. Automatic archive lookups share the public URL path without query or fragment. Sensitive links, private tabs and archive pages are excluded. Disable Auto-read in the Safari popup to stop automatic lookups. Use Read article manually for gates that were missed. A publisher may provide only an excerpt, and a snapshot may be missing.
- Unpaywall checks scholarly articles by DOI. Enter your contact email in the popup. Enable automatic checks to show an open-access link on regular pages with a recognized DOI. Manual lookup also accepts a pasted DOI. The API receives your email and DOI. Forget email disables automatic checks.
- Find on Archive.ph previews the URL before opening an external lookup. No automatic submission. Some articles have no readable snapshot. Tracking tags and fragments are removed. Other query parameters may remain. Check the preview before sharing, especially on private pages.
- Sign in in Folio, then choose Load devices & incoming tabs in Safari. Tap another Send Tab device to send the active regular page. Incoming links are polled on demand. The latest 40 are retained locally. No push notifications.
- Sync open tabs requests tabs access and confirms the snapshot before exchanging URLs and titles with Mozilla. It uses only the tabs engine. Remote links open individually. No Safari bookmark, history or password import. Keep open-tab sync enabled in Firefox. Private tabs and tabs without clear privacy status are excluded. Regular URLs can contain sensitive data.
- Disconnect removes local account state, cached tabs and inbox. It does not remove previously sent links from recipients.

## Verification

Run `python3 scripts/filters.py && node Tests/test.js && node Tests/popup.js && node Tests/papers.js && node Tests/channel.js && python3 Tests/feed.py` from the project root. The popup test uses mock browser and native messaging APIs. On a device, verify the rules toggle against a subresource from doubleclick.net, try an archive lookup, then test both directions with a second Firefox device. Confirm a private tab never appears on the other device, sign out and verify the popup requests sign-in.

Mozilla iOS source and licensing are available at https://github.com/mozilla-mobile/firefox-ios/tree/c2ccda19ef13c993154e0c8456d4a75c64cdf49f/MozillaRustComponents and https://github.com/mozilla/application-services . Review dependency notices before distribution.

## Distribution

The workflow verifies the package, publishes the re-signable IPA and compares the uploaded files before committing source.json. The public feed is https://raw.githubusercontent.com/soum91/folio/main/source.json.

### Sign-in storage

Sign in inside Folio. Mozilla controls cookie expiry. Folio uses WebKit's persistent site store and stores the Mozilla SDK account in the device-only Keychain. It never saves your password itself. If initial Sync authorization fails, the in-app Mozilla website remains available. Use Retry Sync authorization to connect Firefox. Website sign-in alone does not enable tab exchange. Disconnect Firefox or Forget saved sign-in clears the local account, tabs, inbox and in-app web data. Keep the same signing identity and App Group when updating.

### Checking Safari sharing after signing

Keep FolioSafari.appex in the app. Both the app and extension must be signed for the same team with profiles allowing group.app.folio.safari or a matching team-qualified group. A profile that lacks the group cannot grant it by keeping an entitlement alone. Open Folio → Safari sharing to check container access on the device. If your signer changes the group or signing team, you may need to sign in again. Never upload your private signing key to an issue report.
