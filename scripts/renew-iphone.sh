#!/bin/zsh
# Re-signs and reinstalls KinoWatch on the iPhone before its free 7-day provisioning profile expires.
# Run hourly by launchd (install with scripts/install-renewal.sh); `--force` renews now regardless of time left.
# Quietly retries on the next run while the iPhone is unreachable; notifies on success and on real failures.
# Needs KINO_TEAM_ID, KINO_BUNDLE_ID and KINO_DEVICE_ID, from the environment or the project's .env file.

set -u

readonly PROJECT_DIR=${0:A:h:h}
[[ -r $PROJECT_DIR/.env ]] && { set -a; source "$PROJECT_DIR/.env"; set +a; }
for var in KINO_TEAM_ID KINO_BUNDLE_ID KINO_DEVICE_ID; do
    [[ -n ${(P)var:-} ]] || { print -u2 "$var is not set (see .env.example)"; exit 2; }
done
readonly DEVICE_ID=$KINO_DEVICE_ID
readonly APP_ID=$KINO_TEAM_ID.$KINO_BUNDLE_ID
readonly RENEW_BEFORE=$(( 24 * 3600 ))
readonly STATE_DIR="$HOME/Library/Application Support/KinoWatchRenew"
readonly EXPIRY_FILE="$STATE_DIR/installed-expiry"
readonly OLD_PROFILES_DIR="$STATE_DIR/replaced-profiles"
readonly PROFILES_DIR="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
readonly LOCK_DIR="$STATE_DIR/lock"

log() { print -r -- "$(date '+%Y-%m-%d %H:%M:%S') $*"; }

notify() {
    /usr/bin/osascript -e "display notification \"$1\" with title \"KinoWatch iPhone renewal\"" >/dev/null 2>&1
}

# Like `notify`, but at most once per 6 hours per `key`, so hourly retries don't repeat the same alert.
notify_throttled() {
    local stamp="$STATE_DIR/notified-$1" now=$(/bin/date +%s) last
    [[ -r $stamp ]] && last=$(<"$stamp") || last=0
    [[ $last == <-> ]] || last=0
    (( now - last < 6 * 3600 )) && return
    print -r -- "$now" >"$stamp"
    notify "$2"
}

# Describes the time left on the installed copy, for alerts.
time_left() {
    (( remaining > 0 )) && print -r -- "The app stops working in $(( remaining / 3600 ))h." \
        || print -r -- "The app on the iPhone has expired."
}

fail() {
    log "ERROR: $1"
    notify "$1"
    exit 1
}

# Prints a provisioning profile's expiry as Unix seconds.
profile_expiry() {
    local iso
    iso=$(/usr/bin/security cms -D -i "$1" 2>/dev/null | /usr/bin/plutil -extract ExpirationDate raw -o - - 2>/dev/null) || return 1
    /bin/date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$iso" +%s
}

# Prints the cached Xcode profiles that sign this app.
cached_profiles() {
    local profile
    for profile in "$PROFILES_DIR"/*.mobileprovision(N); do
        /usr/bin/security cms -D -i "$profile" 2>/dev/null \
            | /usr/bin/plutil -extract Entitlements.application-identifier raw -o - - 2>/dev/null \
            | /usr/bin/grep -qx "$APP_ID" && print -r -- "$profile"
    done
}

device_reachable() {
    /usr/bin/xcrun devicectl list devices 2>/dev/null | /usr/bin/grep "$DEVICE_ID" | /usr/bin/grep -q 'available'
}

# Moves the app's cached profiles aside: Xcode keeps reusing a cached profile until it expires, so a fresh
# 7-day one is only issued early once the old one is out of the way. Kept, not deleted, so a failed build
# can put them back.
set_aside_profiles() {
    local profile
    /bin/mkdir -p "$OLD_PROFILES_DIR"
    cached_profiles | while IFS= read -r profile; do
        /bin/mv -f "$profile" "$OLD_PROFILES_DIR/" && log "set aside ${profile:t}"
    done
}

restore_profiles() {
    local profile
    for profile in "$OLD_PROFILES_DIR"/*.mobileprovision(N); do
        [[ -e "$PROFILES_DIR/${profile:t}" ]] || /bin/mv "$profile" "$PROFILES_DIR/"
    done
}

renew() {
    local build_dir app new_expiry
    build_dir=$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/kinowatch-renew.XXXXXX") || fail "Could not create a build folder."
    trap "/bin/rm -rf '$build_dir'; /bin/rmdir '$LOCK_DIR' 2>/dev/null" EXIT

    set_aside_profiles
    log "building"
    if ! /usr/bin/xcodebuild -project "$PROJECT_DIR/KinoWatch.xcodeproj" -scheme KinoWatch -configuration Release \
        -destination "id=$DEVICE_ID" -derivedDataPath "$build_dir" -allowProvisioningUpdates build \
        >"$build_dir/build.log" 2>&1; then
        /usr/bin/grep -E 'error:' "$build_dir/build.log" | /usr/bin/sort -u | /usr/bin/head -5
        restore_profiles
        fail "Build failed. If Xcode's Apple ID sign-in lapsed, sign in again in Xcode → Settings → Accounts."
    fi

    app="$build_dir/Build/Products/Release-iphoneos/KinoWatch.app"
    new_expiry=$(profile_expiry "$app/embedded.mobileprovision") || fail "Built app has no readable profile."
    if (( new_expiry <= installed_expiry )); then
        fail "Xcode did not issue a newer profile (expires $(/bin/date -r "$new_expiry")). Will retry."
    fi

    log "installing (new profile expires $(/bin/date -r "$new_expiry"))"
    /usr/bin/xcrun devicectl device install app --device "$DEVICE_ID" "$app" >"$build_dir/install.log" 2>&1 \
        || fail "Install on the iPhone failed; unlock it and keep it nearby. $(time_left) Will retry hourly."

    print -r -- "$new_expiry" >"$EXPIRY_FILE"
    log "renewed until $(/bin/date -r "$new_expiry")"
    notify "Reinstalled on the iPhone. Works until $(/bin/date -r "$new_expiry" '+%a %d %b, %H:%M')."
}

/bin/mkdir -p "$STATE_DIR"
/bin/mkdir "$LOCK_DIR" 2>/dev/null || { log "another run is in progress"; exit 0; }
trap "/bin/rmdir '$LOCK_DIR' 2>/dev/null" EXIT

[[ -r $EXPIRY_FILE ]] && installed_expiry=$(<"$EXPIRY_FILE") || installed_expiry=0
[[ $installed_expiry == <-> ]] || installed_expiry=0
remaining=$(( installed_expiry - $(/bin/date +%s) ))

if [[ ${1:-} != --force ]] && (( remaining > RENEW_BEFORE )); then
    log "$(( remaining / 3600 ))h left, nothing to do"
    exit 0
fi
if ! device_reachable; then
    log "iPhone not reachable, will retry"
    notify_throttled unreachable "Can't reach the iPhone to renew KinoWatch. Unlock it and connect it by cable or to this Wi-Fi. $(time_left)"
    exit 0
fi
renew
