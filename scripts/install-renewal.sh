#!/bin/zsh
# Installs (or updates) the hourly launchd job that runs renew-iphone.sh, baking the current KINO_* settings
# into it, since launchd jobs don't see your shell environment.

set -eu

readonly PROJECT_DIR=${0:A:h:h}
[[ -r $PROJECT_DIR/.env ]] && { set -a; source "$PROJECT_DIR/.env"; set +a; }
for var in KINO_TEAM_ID KINO_BUNDLE_ID KINO_DEVICE_ID; do
    [[ -n ${(P)var:-} ]] || { print -u2 "$var is not set (see .env.example)"; exit 2; }
done

readonly LABEL=$KINO_BUNDLE_ID.renew
readonly PLIST=$HOME/Library/LaunchAgents/$LABEL.plist
readonly LOG=$HOME/Library/Logs/KinoWatchRenew.log
readonly DOMAIN=gui/$(id -u)

/bin/mkdir -p "${PLIST:h}"
/bin/cat >"$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$LABEL</string>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/zsh</string>
        <string>$PROJECT_DIR/scripts/renew-iphone.sh</string>
    </array>
    <key>EnvironmentVariables</key>
    <dict>
        <key>KINO_TEAM_ID</key>
        <string>$KINO_TEAM_ID</string>
        <key>KINO_BUNDLE_ID</key>
        <string>$KINO_BUNDLE_ID</string>
        <key>KINO_DEVICE_ID</key>
        <string>$KINO_DEVICE_ID</string>
    </dict>
    <key>StartInterval</key>
    <integer>3600</integer>
    <key>RunAtLoad</key>
    <true/>
    <key>ProcessType</key>
    <string>Background</string>
    <key>StandardOutPath</key>
    <string>$LOG</string>
    <key>StandardErrorPath</key>
    <string>$LOG</string>
</dict>
</plist>
PLIST
/usr/bin/plutil -lint -s "$PLIST"

/bin/launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
/bin/launchctl bootstrap "$DOMAIN" "$PLIST"
print "Installed $LABEL; it runs hourly and logs to $LOG"
print "Remove with: launchctl bootout $DOMAIN/$LABEL && rm '$PLIST'"
