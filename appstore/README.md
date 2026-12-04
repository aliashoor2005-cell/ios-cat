# فاتورتي — App Store version (native, iOS 15+)

Native SwiftUI app for iPhone and iPad with the same features as the iPad 4
build: Cat Printer over Bluetooth LE, point-of-sale home screen with sections,
cart, invoice / recharge printing, invoice settings, event log, Arabic /
English / Kurdish, dark / light.

- Minimum iOS: **15.0** (the lowest deployment target Xcode 26 accepts for App Store uploads)
- Built with **Xcode 26 / iOS 26 SDK** on GitHub's `macos-26` runners — no Mac needed
- No UIWebView, no tracking, no data collection; Bluetooth permission text in Info.plist;
  privacy manifest `PrivacyInfo.xcprivacy`; photos via the system picker (no photo permission)

## Every push

`.github/workflows/appstore.yml` builds the app and attaches
`Fatorati-unsigned-IPA` to the run (Actions tab). The unsigned IPA can be
installed for testing with a re-signing tool (e.g. Sideloadly with your Apple ID).

## Uploading to App Store Connect (one-time setup)

1. Join the **Apple Developer Program** (99 USD / year).
2. In **App Store Connect → Apps → +**, create the app with a Bundle ID, e.g.
   `com.yourname.fatorati` (register it first under Certificates, IDs & Profiles → Identifiers).
3. **App Store Connect → Users and Access → Integrations → App Store Connect API**:
   create a key with the **Admin** role (needed for cloud-managed signing) and download the `.p8` file.
4. In the GitHub repo → **Settings → Secrets and variables → Actions** add:
   | Kind | Name | Value |
   |---|---|---|
   | Secret | `APPLE_TEAM_ID` | Team ID (developer.apple.com → Membership) |
   | Secret | `ASC_KEY_ID` | the API key's Key ID |
   | Secret | `ASC_ISSUER_ID` | the Issuer ID shown above the keys list |
   | Secret | `ASC_KEY_P8` | full text of the `.p8` file |
   | Variable | `BUNDLE_ID` | your Bundle ID |
5. **Actions → App Store app → Run workflow**, tick **upload**. The build appears in
   App Store Connect → TestFlight after processing; then submit it for review.

## App Store compliance checklist

Already done in the app: no UIWebView, no tracking/ads/data collection, privacy manifest,
Bluetooth permission text, system photo picker, in-app privacy screen (menu → الخصوصية),
no third-party trademarks (the mobile-top-up receipt feature naming Zain/Asiacell/Korek was
removed from this version), iOS 26 SDK build, export-compliance flag set.

You still need to do in App Store Connect (cannot be done from code):
1. Enable GitHub Pages: repo **Settings → Pages → Deploy from branch → `main` / `docs`**
   (merge this branch into `main` first). Privacy URL becomes
   `https://aliashoor2005-cell.github.io/ios-cat/privacy.html` (also used in the app).
2. Fill **App Privacy** → "Data Not Collected".
3. Age rating questionnaire (all "None") → 4+.
4. Support URL (the GitHub issues page works), description, keywords, category **Business** or **Productivity**.
5. Screenshots: iPhone 6.9" and iPad 13".
6. Review notes: "Prints receipts to Bluetooth thermal printers (GT01/GB/MX series). Without a printer, all
   other features work; tap print to see the printer search screen." Attach a short demo video link.
7. Use your own Bundle ID (repo variable `BUNDLE_ID`), and do not use Apple or other company logos in the icon or screenshots.

For review you also need: screenshots (iPhone 6.9" and iPad 13"), a short description,
a privacy-policy URL, the App Privacy answers ("Data Not Collected"), and in the review
notes a line saying the app prints to Bluetooth Cat thermal printers (GT01/GB/MX series).

## Local build (on a Mac)

```sh
brew install xcodegen
cd appstore && xcodegen generate && open Fatorati.xcodeproj
```
