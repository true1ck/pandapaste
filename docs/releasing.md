# Releasing PandaPaste for macOS

This project ships a notarized `PandaPaste.app` as a GitHub release asset.

## GitHub Actions secrets

Add these repository secrets before running the release workflow:

* `MACOS_DEVELOPER_ID_P12_BASE64`: Base64-encoded `.p12` export of your `Developer ID Application` certificate.
* `MACOS_DEVELOPER_ID_P12_PASSWORD`: Password used when exporting the `.p12`.
* `MACOS_KEYCHAIN_PASSWORD`: Temporary password used for the CI keychain.
* `APPLE_ID`: Apple ID email used for notarization.
* `APPLE_APP_SPECIFIC_PASSWORD`: App-specific password created for the Apple ID above.
* `APPLE_TEAM_ID`: Your Apple Developer team ID.

To create the base64 secret locally:

```sh
base64 -i DeveloperIDApplication.p12 | pbcopy
```

## Automated release flow

The workflow in `.github/workflows/release-macos.yml` runs when:

* a GitHub release is published
* you trigger it manually from `Actions > Release macOS App`

What it does:

* imports the `Developer ID Application` certificate into a temporary keychain
* archives the app from `Maccy.xcodeproj`
* exports a `developer-id` signed app
* notarizes the zipped app with `notarytool`
* staples the notarization ticket to the app
* rebuilds the final ZIP with `ditto`
* uploads the ZIP as both a workflow artifact and, when requested, a GitHub release asset

## Manual local release

If you want to sign and notarize locally before uploading in the browser:

```sh
xcodebuild \
  -project Maccy.xcodeproj \
  -scheme Maccy \
  -configuration Release \
  -destination "generic/platform=macOS" \
  -archivePath "$PWD/build/PandaPaste.xcarchive" \
  archive
```

Create `build/ExportOptions.plist` with:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key>
  <string>developer-id</string>
  <key>signingStyle</key>
  <string>automatic</string>
  <key>stripSwiftSymbols</key>
  <true/>
  <key>teamID</key>
  <string>YOUR_TEAM_ID</string>
</dict>
</plist>
```

Export, notarize, staple, and package:

```sh
xcodebuild \
  -exportArchive \
  -archivePath "$PWD/build/PandaPaste.xcarchive" \
  -exportOptionsPlist "$PWD/build/ExportOptions.plist" \
  -exportPath "$PWD/build/export"

xcrun notarytool store-credentials "pandapaste-notary" \
  --apple-id "YOUR_APPLE_ID" \
  --team-id "YOUR_TEAM_ID" \
  --password "YOUR_APP_SPECIFIC_PASSWORD"

ditto -c -k --sequesterRsrc --keepParent \
  "$PWD/build/export/PandaPaste.app" \
  "$PWD/build/PandaPaste-3.0.1.zip"

xcrun notarytool submit "$PWD/build/PandaPaste-3.0.1.zip" \
  --keychain-profile "pandapaste-notary" \
  --wait

xcrun stapler staple -v "$PWD/build/export/PandaPaste.app"
spctl -a -vv "$PWD/build/export/PandaPaste.app"

ditto -c -k --sequesterRsrc --keepParent \
  "$PWD/build/export/PandaPaste.app" \
  "$PWD/build/PandaPaste-3.0.1.zip"
```

## Release asset naming

Use this exact asset name format:

* `PandaPaste-<version>.zip`

For example:

* `PandaPaste-3.0.1.zip`
