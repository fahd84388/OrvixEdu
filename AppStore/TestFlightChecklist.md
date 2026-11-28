# TestFlight & App Store Build Verification Checklist (macOS + Xcode)

> Note: Xcode and iOS Simulator only run on macOS. Run the steps below on a Mac with Xcode 15+ / 16+ installed.

## 1. Open & Build on Simulator
1. Open `OrvixEdu/OrvixEdu.xcodeproj` in Xcode.
2. Select your Apple Developer Team under **Signing & Capabilities**.
3. Run unit tests (`Cmd + U`) or via terminal:
   ```bash
   xcodebuild test \
     -project OrvixEdu.xcodeproj \
     -scheme OrvixEdu \
     -destination 'platform=iOS Simulator,name=iPhone 16'
   ```
4. Test both **Arabic (RTL)** and **English (LTR)** + **Dark/Light Mode** in Simulator.

## 2. Archive for TestFlight / App Store
```bash
xcodebuild archive \
  -project OrvixEdu.xcodeproj \
  -scheme OrvixEdu \
  -configuration Release \
  -archivePath build/OrvixEdu.xcarchive
```

## 3. Export IPA for App Store Connect
```bash
xcodebuild -exportArchive \
  -archivePath build/OrvixEdu.xcarchive \
  -exportPath build/Export \
  -exportOptionsPlist AppStore/ExportOptions.plist
```

## 4. APNs Push Notifications Setup
1. Enable **Push Notifications** capability in Xcode (and set `aps-environment` to `production` for Release / App Store builds).
2. Upload your APNs `.p8` key to Apple Developer Portal and link it to your Cloudflare Worker / Firebase Cloud Messaging push sender so iOS device tokens registered via `/register-token` receive remote pushes.
