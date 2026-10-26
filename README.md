# GasTracker (iOS)

Native Swift / SwiftUI implementation of Gas Tracker for iOS, replicated from the Android version with full iOS-native features:
- **Fill-ups Tracker**: Fuel & electric charge logging, full-tank and missed-fill-up support, trip mileage, and odometer tracking.
- **Insights & Analytics**: Built-in Swift Charts for efficiency over time, monthly spending bars, price trends, and key efficiency statistics.
- **Garage**: Multi-vehicle management with custom accent colors, vehicle types (Car, SUV, Truck, Van, Motorcycle, Scooter), and powertrain options (Gas vs EV).
- **Compare**: Cross-vehicle side-by-side efficiency and total cost analysis.
- **Data & Backup**: Bidirectional CSV import and export 100% compatible with Android Gas Tracker exports, including legacy formats.

## Building & Testing

```bash
# Run unit tests
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swift test

# Build iOS release app
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun xcodebuild -project GasTracker.xcodeproj -scheme GasTracker -destination "generic/platform=iOS" CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO -configuration Release build
```
