# GasTracker (iOS)

Native Swift / SwiftUI implementation of Gas Tracker for iOS (iOS 16+), at full feature and visual-feel parity with Gas Tracker for Android v2.0.2:

- **Sport Design System**: Bold geometric typography with tabular numerals (`monospacedDigit`), `ThemeMode` (System, Light, Dark), 6 swappable accent palettes (`Sport`, `Fresh`, `Ocean`, `Lime`, `Berry`, `Graphite`), bold dark `HeroBlock` summaries, and a custom bottom bar with 4 tabs (`Insights`, `History`, `Compare`, `Garage`) flanking the raised center **Add / Save** action button.
- **Fill-ups & EV Charges**: Full unit conversion (US/Imperial gallons, liters, miles, kilometers, MPG, MPG (imp), L/100 km, km/L) and first-class EV support (`kWh`, `mi/kWh`, `km/kWh`, `kWh/100 mi`, `kWh/100 km`) stored in canonical units so switching units never rewrites data. Supports trip vs. odometer mode, full-tank and missed-previous flags, customizable choice chips (`ChoicesView`), and Undo toast on save or delete.
- **Insights & Interactive Charts**: Timeframe selector (`3M`, `6M`, `12M`, `All`), `MonotoneCubic` smooth line charts with drag-scrub tooltips, stacked per-vehicle monthly spend bars, percent-change badges, and strict gas/EV metric separation under "All Vehicles".
- **History, Search & Outliers**: Multi-word search (`HistorySearch`) plus structured filters (vehicle, station, grade, date range, outliers, gas/electric), dedicated `EntryDetailView`, and automatic outlier detection (`Outliers`) with one-tap vehicle reassignment suggestions.
- **Garage & Compare**: Custom `VehicleArtView` vector silhouettes for all 6 vehicle types (Car, SUV, Truck, Van, Motorcycle, Scooter) with EV badges, dedicated `VehicleDetailView`, and side-by-side `CompareView` across cost per distance, efficiency (with MPGe for EVs), and monthly spend.
- **Backup & WebDAV TLS Pinning**: Android-compatible `BackupFormat` v2 JSON backups with SHA-256 content hashing, Merge or Replace restore with Undo Restore safety snapshots, retention pruning, Backup Health banner and schedule settings, local/iCloud Drive folder backups, and HTTPS-only WebDAV backups with Apple Keychain password storage and self-signed TLS certificate inspection & exact SHA-256 leaf pinning (without any trust-all manager).
- **CSV Import & Export**: Bidirectional CSV import/export 100% compatible with Android Gas Tracker, including legacy 5-column exports.

## Building & Testing

```bash
# Run GasTrackerKit unit tests
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swift test

# Build iOS Release app (unsigned verification)
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun xcodebuild \
  -project GasTracker.xcodeproj \
  -scheme GasTracker \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -derivedDataPath build/DerivedData \
  CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO \
  build
```

`swift test` also starts `Tests/webdav_server.py`, a small WebDAV server that only this computer can reach, and backs up to it.

`Tests/GasTrackerUITests` goes through the whole app in the simulator and saves a picture of every screen. CI runs it on a large and a small iPhone and keeps the pictures of a pull request as `ios-screens` for a week.

## How the data is stored

Everything is in one file, `Documents/GasTracker/gas_tracker.json`. The app keeps a copy of it from the last start that went well. A file that can't be read is never overwritten: it is moved aside, the copy is used, and the app says so.
