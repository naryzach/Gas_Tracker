# Releasing Gas Tracker on Google Play

Application ID: `com.naryzach.gastracker` (debug builds are `com.naryzach.gastracker.debug`, so they install beside the real app).

## What is already set up

| Item | State |
| --- | --- |
| Application ID and code package | `com.naryzach.gastracker` for both |
| Version | `versionCode 3`, `versionName 2.0.1` in `app/build.gradle.kts`. Raise `versionCode` for every upload (Play already has 2). |
| Target SDK | 36. Google requires API 36 for new apps and updates from 31 Aug 2026. |
| Code shrinking | R8 is on for release builds (`isMinifyEnabled` and `isShrinkResources`, rules in `app/proguard-rules.pro`). It cleared Play's "DEX code optimization" warning about obfuscation at 1%. The bundle carries its mapping file (`BUNDLE-METADATA/.../proguard.map`), so Play Console de-obfuscates crash reports on its own. |
| Edge to edge | `MainActivity` calls `enableEdgeToEdge()`; `GasApp` pads for the status bar, camera cutout, side navigation bar (landscape), bottom navigation bar and keyboard. Checked in portrait and landscape with a cutout and 3-button navigation. |
| Native code | Only two small AndroidX libraries, both 16 KB page-size aligned (Play requires this). |
| Permissions | Internet (only for a NAS server the user sets up), plus the network-state, wake-lock and boot permissions WorkManager needs for scheduled backups. No location, contacts, storage, camera or ads. |
| Foreground services | None are used, so Play's foreground-service declaration does not apply. |
| Format | Play wants an Android App Bundle (`.aab`), not an APK. |

## Building the bundle

The bundle has to be signed with an **upload key**. The project signs from a git-ignored file, so no password is ever committed:

1. Copy `keystore.properties.example` to `keystore.properties` (next to `settings.gradle.kts`) and fill in the keystore path, store password, key alias and key password.
2. Run `./gradlew bundleRelease`.
3. The file is `app/build/outputs/bundle/release/app-release.aab`.

Or in Android Studio: Build > Generate Signed App Bundle / APK > Android App Bundle.

**Which key?** With Play App Signing (the default for new apps) Google holds the real signing key and your key is only the *upload* key. You can reuse `gas_tracker.jks` or make a new one. Keep a copy of the keystore and its passwords somewhere safe outside this repository. If an upload key is ever lost, Play support can reset it, which is the main benefit of Play App Signing.

## Moving existing data: read this first

A new application ID is a different app to Android. Data in the old app (`com.example.gastracker`, or the debug build) is **not** visible to the new one, and installing the new one does not touch the old one. To carry your history over, before removing anything:

1. In the old app, export your fill-ups to CSV. In the newer debug build, either export a CSV or use Settings > Backup > Back up now to a folder.
2. In the new app, use Settings > Import from CSV, or Settings > Backup > Restore from a file for a backup.

CSV carries fill-ups and vehicles. A backup file also carries units, theme and the editable fuel and charging choices.

## Play Console checklist

**App content**
- Privacy policy: required. A draft is in `privacy-policy.md`. It must be at a public web address, so a private GitHub repository will not work; a GitHub Pages site, a public gist or any web page you control will.
- Ads: No.
- App access: all features are available without an account or login.
- Target audience: adults and general use (not designed for children).
- Content rating questionnaire: no violence, gambling, user-generated sharing or location, so it should come out as Everyone.
- Data safety (see below).
- Government, financial and health declarations: none apply.

**Store listing**
- Category: Auto & Vehicles. Free, no in-app purchases.
- Graphics are ready in `docs/play-store/`:
  - `icon-512.png`: the app icon (512 x 512 PNG).
  - `feature-graphic-1024x500.png`: the banner (24-bit PNG, no transparency).
  - `screenshots/01` to `07`: phone screenshots (1080 x 2160, 24-bit PNG, no transparency) in the suggested order: Fill up, Insights, Charge up, Garage, Compare, History search, dark mode. Play accepts a longest side up to twice the shortest, and these are exactly 2:1.
  - All screenshots use made-up vehicles and data, not real fill-ups. Play recommends at least four screenshots; seven are included and you can leave some out.
- Short description (80 characters max) and full description (see below).
- Contact email.

**Testing rule for new accounts.** If your developer account is a personal account created after 13 November 2023, Play requires a closed test with at least 12 testers opted in for 14 days in a row before you can apply for production access. Organization accounts and older personal accounts are exempt. Check the Dashboard in Play Console to see whether it applies to you.

## Data safety answers

These follow what the app actually does. Check them against the current form when you fill it in.

- Does the app collect or share user data? **No.** Everything is stored on the phone. There are no accounts, analytics, crash reporting or ads, and nothing is sent to the developer.
- Optional backups go only where the user chooses: a folder through Android's file picker (which may be a cloud app the user already has), or a WebDAV address the user types in, over HTTPS. This is a user-initiated transfer to the user's own destination.
- Is data encrypted in transit? **Yes** (HTTPS is required for server backups; plain http addresses are refused).
- Can users ask for their data to be deleted? Yes: Settings > Delete all fill-ups, deleting a vehicle, or uninstalling the app. Backups the user made live where the user put them.

## Store listing text (draft)

**Short description**
Log fill-ups and charging, see what you spend, and compare your vehicles.

**Full description**
Gas Tracker is a fast, clean way to keep track of fuel, charging and costs for every vehicle you own.

Log a fill-up in seconds: amount, price and distance, with the odometer or trip counter, whichever you prefer. Extras like station, fuel grade, octane and notes are tucked away until you want them.

- Gas and electric: track gallons or liters for gas vehicles and kWh for electric ones, with efficiency in MPG, L/100 km, km/L, mi/kWh or kWh/100 km. Switch units any time.
- Insights: spending by month, price trends and efficiency over time. Touch any chart to read exact values.
- Compare vehicles side by side on cost per mile, efficiency and monthly spend.
- History with search: find any fill-up by vehicle, station, month, amount or note.
- Garage: a little illustration for every car, SUV, truck, van, motorcycle or scooter.
- Backups: save to a folder (including Google Drive, OneDrive, Dropbox or Nextcloud through your phone's file picker) or to your own NAS over WebDAV, on a schedule if you like. Restore any time.
- Import and export CSV.
- Light, dark and six color palettes.

No account, no ads, no tracking. Your data stays on your phone unless you choose to back it up somewhere.
