# kino.watch — native iOS & macOS app

A native SwiftUI client for https://kino.watch. One multiplatform target builds for iPhone/iPad and macOS 26.
It signs in through the site's own login page, then reads the same pages and endpoints the website uses
with that session; there is no official API key involved.

- Home with featured titles and shelves; Watching, Bookmarks, History and Browse sections; search.
- Native playback (AVKit) with resume, progress sync, auto-advance, Picture in Picture and track menus.
  Mac: plays inside the main window; Window → Keep on Top (⌥⌘T) floats the window.
- Watchlist, bookmark folders and watched marks sync back to the site.

## Mac
```sh
xcodebuild -project KinoWatch.xcodeproj -scheme KinoWatch -configuration Release \
  -destination 'platform=macOS' -derivedDataPath build CODE_SIGN_IDENTITY=- build
cp -R build/Build/Products/Release/KinoWatch.app /Applications/
```

## iPhone
```sh
xcodebuild -project KinoWatch.xcodeproj -scheme KinoWatch -configuration Release \
  -destination 'id=<device UDID>' -derivedDataPath build -allowProvisioningUpdates build
xcrun devicectl device install app --device <device UDID> build/Build/Products/Release-iphoneos/KinoWatch.app
```
First launch: Settings → General → VPN & Device Management → trust the developer certificate.
With a free Apple ID the install expires after 7 days; a paid Apple Developer account extends it to a year.

## Debug aids (Debug builds)
- `KINO_DEMO=1` — offline sample data.
- `KINO_OPEN_ITEM=<id>` — start on a title page.
- `KINO_SNAPSHOT=<name>` (+ `KINO_SNAPSHOT_DELAY`) — write the window to the app container's tmp as PNG (macOS).
