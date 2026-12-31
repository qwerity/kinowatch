# kino.watch — native iOS & macOS app

A native SwiftUI client for https://kino.watch. One multiplatform target builds for iPhone/iPad and macOS 26.
It signs in through the site's own login page, then reads the same pages and endpoints the website uses
with that session; there is no official API key involved.

- Home with featured titles and shelves; Watching, Bookmarks, History and Browse sections; search.
- Native playback (AVKit) with resume, progress sync, auto-advance, a Next Episode button, Picture in Picture (iPhone)
  and track menus.
  Mac: plays inside the main window with its own auto-hiding bars; the bottom bar shrinks the window to a small
  player, and the top bar's pin button floats the window while a video plays.
- Discover: trending, popular and top rated movies and series from TMDB; this week's trending titles are also on
  Home. Titles kino.watch doesn't have are marked "Not available yet" and open their IMDb page. With an MDBList key it adds IMDb's popular titles and Top 250, and JustWatch's
  streaming charts.
- Productions: series and movies by network or film studio. The lists come from TMDB; each title is looked up on kino.watch
  and confirmed by IMDb ID, and titles without a match are left out. Netflix movies come from a bundled list, refreshed
  with `python3 scripts/update-netflix-movies.py`.
- Trailers: title pages play the site's trailer where it has one, without touching watch progress.
- Watchlist, bookmark folders and watched marks sync back to the site.

## Setup
Signing settings come from environment variables, so nothing personal lives in the repo:

| Variable | What |
|---|---|
| `KINO_TEAM_ID` | Your Apple Developer Team ID (a free Personal Team works) |
| `KINO_BUNDLE_ID` | A bundle identifier unique to you, e.g. `com.yourname.kinowatch` (default `com.example.kinowatch`) |
| `KINO_DEVICE_ID` | Your iPhone's UDID, from `xcrun devicectl list devices` (iPhone scripts only) |
| `TMDB_API_KEY` | Optional [TMDB](https://www.themoviedb.org/settings/api) API key (v3) for Productions and Discover; it is embedded in the built app |
| `MDBLIST_API_KEY` | Optional [MDBList](https://mdblist.com/preferences/) API key for the IMDb and streaming charts in Discover (needs `TMDB_API_KEY` too); it is embedded in the built app |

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

## Debug aids (Debug builds)
- `KINO_DEMO=1` — offline sample data.
- `KINO_OPEN_ITEM=<id>` — start on a title page.
- `KINO_SNAPSHOT=<name>` (+ `KINO_SNAPSHOT_DELAY`) — write the window to the app container's tmp as PNG (macOS).
