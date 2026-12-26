# Gas Tracker

Android and iOS apps for logging fuel and charging. Add vehicles, record each fill-up or charge, and see what you spend and how efficiently each vehicle runs. Data stays on your device unless you set up a backup.

<p>
  <img src="docs/play-store/screenshots/01-fill-up.png" alt="Fill up" width="200">
  <img src="docs/play-store/screenshots/02-insights.png" alt="Insights" width="200">
  <img src="docs/play-store/screenshots/03-charge-up.png" alt="Charge up" width="200">
  <img src="docs/play-store/screenshots/04-garage.png" alt="Garage" width="200">
</p>
<p>
  <img src="docs/play-store/screenshots/05-compare.png" alt="Compare" width="200">
  <img src="docs/play-store/screenshots/06-history-search.png" alt="History search" width="200">
  <img src="docs/play-store/screenshots/07-dark-mode.png" alt="Dark mode" width="200">
</p>

The screenshots use made-up vehicles and data.

## Features

- **Vehicles.** Gas and electric vehicles, with a type (car, SUV, truck, van, motorcycle, scooter), a color, and optional make and model. Electric vehicles use kWh and miles per kWh in place of gallons and MPG.
- **Fill-ups and charges.** Date, amount, price, distance or odometer, full-tank flag, a "missed previous" flag, station or charger, fuel grade or charge type, octane or charging speed, and notes. The choice lists for grades, octane and so on can be edited in Settings.
- **Insights.** Spend by month, average price over time and efficiency, for all vehicles or one at a time.
- **Compare.** Compare vehicles by cost per distance, efficiency or spend per month.
- **History.** Browse and edit past entries. The search box matches every word you type against vehicle, station, notes, grade, date and amounts.
- **Outlier hints.** An entry that looks out of line with a vehicle's usual fill-ups is flagged, with a suggested vehicle when another one fits better.
- **Units and currency.** US or imperial gallons, liters, miles or kilometers, and MPG, L/100 km or km/L. Data is stored in US gallons and miles, so changing units never rewrites it.
- **Appearance.** System, light or dark theme, six accent palettes, and optional wallpaper colors.
- **CSV import and export.** Settings > Import from CSV and Export to CSV. Files always use US gallons and miles. The old five-column export (vehicle, gallons, miles, price, date) can still be imported.
- **Backups.** Manual or scheduled (daily or weekly) backups to a folder you pick with Android's file picker, or to a WebDAV server such as a NAS or Nextcloud. Server addresses must be `https://`. The server password is stored encrypted with a key in the Android keystore. The app keeps the 10 most recent backups at each destination. A backup file is JSON. A backup you start by hand goes on when you leave the app or the screen goes off. On a server it is called `.<name>.tmp` until all of it has arrived, so one that broke off never shows up as a backup; the next good backup clears it away.

The app has no accounts, ads or analytics. The only permission it uses for its own purposes is Internet, to reach a WebDAV server you configure. See [docs/privacy-policy.md](docs/privacy-policy.md).

## Requirements

- JDK 17 or newer (the code targets Java 17)
- Android SDK with platform 37 (`compileSdk 37`; `targetSdk` is 36, `minSdk` is 26)
- Gradle 9.8.1, through the included wrapper
- Android Gradle Plugin 9.4.1 and Kotlin 2.4.21 (set in `gradle/libs.versions.toml`)

## Build and run

Point Gradle at your Android SDK (`ANDROID_HOME`, or `sdk.dir` in `local.properties`), then:

```
./gradlew :app:testDebugUnitTest      # unit tests
./gradlew :app:assembleDebug          # app/build/outputs/apk/debug/app-debug.apk
```

Debug builds use the application ID `com.naryzach.gastracker.debug`, so they install next to the release app with their own data. Install over adb with `adb install -r app/build/outputs/apk/debug/app-debug.apk`.

### Release build

Release builds are signed from a git-ignored `keystore.properties` next to `settings.gradle.kts`. Copy `keystore.properties.example` to `keystore.properties` and fill in the keystore path, passwords and key alias. Without that file the release build is left unsigned.

```
./gradlew bundleRelease               # app/build/outputs/bundle/release/app-release.aab
```

R8 shrinking and obfuscation are on for release builds. [docs/PLAY_RELEASE.md](docs/PLAY_RELEASE.md) has the Google Play release notes.

## Project layout

```
app/src/main/java/com/naryzach/gastracker/
  domain/    models, units, efficiency, analytics, history search (plain Kotlin)
  data/      SQLite storage, CSV, backup formats and engines (SAF and WebDAV)
  ui/        Jetpack Compose screens and theme
app/src/test/                unit tests
docs/play-store/             store icon, feature graphic and screenshots
```

The UI is Jetpack Compose with Material 3 on Android and native SwiftUI (`ios/`) on iOS (iOS 16+, full v2.0.2 feature & Sport design parity). Settings are kept in DataStore on Android and JSON + Keychain on iOS, and WebDAV uses OkHttp on Android and `URLSession` + `Network` SHA-256 TLS pinning on iOS. See [ios/README.md](ios/README.md) for iOS build and test instructions.
