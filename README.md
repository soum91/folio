# Folio for iPhone and iPad

A standalone iOS 16.1+ SwiftUI host and Safari Web Extension. Source package only. No signed build or OAuth registration is included.

## Run

1. On a Mac with current Xcode and Git, install XcodeGen with `brew install xcodegen`. Run `bash build.sh` and open Folio.xcodeproj. The script checks out MozillaRustComponents from a pinned Firefox iOS revision. Swift Package Manager downloads the binary using Mozilla’s checksum. Use a recent Xcode release that supports the pinned Swift package.
2. Set FOLIO_ID to a unique reverse-DNS identifier in project build settings. Use the same Apple team for both targets. Provision App Groups for group.<FOLIO_ID> and Keychain Sharing for <FOLIO_ID>.account under the same app identifier prefix. Keep the extension embedded. Generic sideloaders can strip these entitlements, breaking account sharing.
3. For Mozilla integration set FXA_CLIENT_ID in project build settings to your registered public Mozilla client. Register the exact redirect `foliosync://oauth/callback` and obtain approval for `profile` and `https://identity.mozilla.com/apps/oldsync` including scoped keys. A normal Mozilla account alone does not supply this registration. Availability depends on Mozilla. Do not embed a client secret or another app’s credentials. Without registration the blocker and article lookup work independently of the account code.
4. Build and run Folio on iPhone. Enable Folio under Settings → Apps → Safari → Extensions (Settings → Safari on older versions). Grant site access as needed. Open a web page and select Folio in Safari's page menu.
5. For an unsigned build run `bash build.sh ipa` with FXA_CLIENT_ID set in the environment if available. The Actions workflow on main and manual runs uses a repository variable of that name. The unsigned IPA requires signing both targets with matching entitlements before installation.

## Controls and limits

- Block ads toggles 47,831 network rules plus 13,072 generic CSS selectors adapted from EasyList. Reload after changing it. Main frame navigation is excluded. Only plain ad domains and simple generic ID/class selectors are imported. Site exceptions, scriptlets and automatic updates are unsupported. Disable blocking and reload if a site breaks. See Filters/NOTICE.txt for CC BY-SA credits.
- Unpaywall checks scholarly articles by DOI. Enter your contact email in the popup. Enable automatic checks to show an open-access link on regular pages with a recognized DOI. Manual lookup also accepts a pasted DOI. The API receives your email and DOI. Forget email disables automatic checks.
- Find on Archive.ph previews the URL before opening an external lookup. No automatic submission. Some articles have no readable snapshot. Tracking tags and fragments are removed. Other query parameters may remain. Check the preview before sharing, especially on private pages.
- Sign in in Folio, then choose Load devices & incoming tabs in Safari. Tap another Send Tab device to send the active regular page. Incoming links are polled on demand. The latest 40 are retained locally. No push notifications.
- Sync open tabs requests tabs access and confirms the snapshot before exchanging URLs and titles with Mozilla. It uses only the tabs engine. Remote links open individually. No Safari bookmark, history or password import. Keep open-tab sync enabled in Firefox. Private tabs and tabs without clear privacy status are excluded. Regular URLs can contain sensitive data.
- Disconnect removes local account state, cached tabs and inbox. It does not remove previously sent links from recipients.

## Verification

Run `python3 scripts/filters.py && node Tests/test.js && node Tests/popup.js && node Tests/papers.js && python3 Tests/feed.py` from the project root. The popup test uses mock browser and native messaging APIs. On a device, verify the rules toggle against a subresource from doubleclick.net, try an archive lookup, then test both directions with a second Firefox device. Confirm a private tab never appears on the other device, sign out and verify the popup requests sign-in.

Mozilla iOS source and licensing are available at https://github.com/mozilla-mobile/firefox-ios/tree/c2ccda19ef13c993154e0c8456d4a75c64cdf49f/MozillaRustComponents and https://github.com/mozilla/application-services . Review dependency notices before distribution.

## Distribution

The workflow verifies the package, publishes the unsigned release and compares the uploaded files before committing source.json. The planned public feed is https://raw.githubusercontent.com/soum91/folio/main/source.json and is empty until the first successful build.
