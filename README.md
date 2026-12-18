# kino.watch — native iOS & macOS app

A native SwiftUI client for https://kino.watch. One multiplatform target builds for iPhone/iPad and macOS 26.
It signs in through the site's own login page, then reads the same pages and endpoints the website uses
with that session; there is no official API key involved.

- Home with featured titles and shelves; Watching, Bookmarks, History and Browse sections; search.
- Native playback (AVKit) with resume, progress sync, auto-advance, Picture in Picture (iPhone) and track menus.
  Mac: plays inside the main window with its own auto-hiding bars; the bottom bar shrinks the window to a small
  player, and the top bar's pin button floats the window while a video plays.
- Watchlist, bookmark folders and watched marks sync back to the site.

## Setup
Signing settings come from environment variables, so nothing personal lives in the repo:

| Variable | What |
|---|---|
| `KINO_TEAM_ID` | Your Apple Developer Team ID (a free Personal Team works) |
| `KINO_BUNDLE_ID` | A bundle identifier unique to you, e.g. `com.yourname.kinowatch` (default `com.example.kinowatch`) |
| `KINO_DEVICE_ID` | Your iPhone's UDID, from `xcrun devicectl list devices` (iPhone scripts only) |

Copy `.env.example` to `.env` (git-ignored), fill it in, and load it into the shell before building:
```sh
set -a; source .env; set +a
```
To build from the Xcode app instead, make the variables visible to it and restart Xcode:
`launchctl setenv KINO_TEAM_ID <team id>` (likewise `KINO_BUNDLE_ID`), or set the team in the target's
Signing & Capabilities tab without committing that change.

## Mac
```sh
xcodebuild -project KinoWatch.xcodeproj -scheme KinoWatch -configuration Release \
  -destination 'platform=macOS' -derivedDataPath build CODE_SIGN_IDENTITY=- build
cp -R build/Build/Products/Release/KinoWatch.app /Applications/
```

## iPhone
```sh
xcodebuild -project KinoWatch.xcodeproj -scheme KinoWatch -configuration Release \
  -destination "id=$KINO_DEVICE_ID" -derivedDataPath build -allowProvisioningUpdates build
xcrun devicectl device install app --device "$KINO_DEVICE_ID" build/Build/Products/Release-iphoneos/KinoWatch.app
```
First launch: Settings → General → VPN & Device Management → trust the developer certificate.
With a free Apple ID the install expires after 7 days; a paid Apple Developer account extends it to a year.

### Automatic renewal (free Apple ID)
`scripts/install-renewal.sh` installs an hourly launchd job running `scripts/renew-iphone.sh`. Within 24 hours of
expiry it rebuilds with a fresh 7-day profile and reinstalls on the iPhone, with a Mac notification on success,
on failure, or when the iPhone can't be reached. It runs while you're logged in and the iPhone is on USB or the
same Wi-Fi. `scripts/renew-iphone.sh --force` renews immediately. Log: `~/Library/Logs/KinoWatchRenew.log`.

## Debug aids (Debug builds)
- `KINO_DEMO=1` — offline sample data.
- `KINO_OPEN_ITEM=<id>` — start on a title page.
- `KINO_SNAPSHOT=<name>` (+ `KINO_SNAPSHOT_DELAY`) — write the window to the app container's tmp as PNG (macOS).
