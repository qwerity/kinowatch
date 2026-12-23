#!/bin/zsh
# Replaces /Applications/KinoWatch.app with the Release build in build/ and opens it.
# Build first (see README.md). Without a valid new build, the installed app is left as it is.

set -eu

readonly PROJECT_DIR=${0:A:h:h}
readonly BUILD=$PROJECT_DIR/build/Build/Products/Release/KinoWatch.app
readonly INSTALLED=/Applications/KinoWatch.app

[[ -d $BUILD ]] || { print -u2 "No new build at $BUILD; build it first (see README.md)"; exit 1; }
/usr/bin/codesign --verify "$BUILD" || { print -u2 "The new build's signature is invalid; build it again"; exit 1; }

is_running() { /usr/bin/pgrep -f "^$INSTALLED/Contents/MacOS/KinoWatch" >/dev/null }

if is_running; then
    /usr/bin/osascript -e "quit app \"$INSTALLED\""
    for _ in {1..20}; do
        is_running || break
        /bin/sleep 0.5
    done
    if is_running; then
        print -u2 "KinoWatch is still running; quit it and try again"
        exit 1
    fi
fi

# Moved into place rather than copied over: rewriting a signed executable in place makes macOS kill it at launch.
/bin/rm -rf "$INSTALLED"
/bin/mv "$BUILD" "$INSTALLED"
/usr/bin/open "$INSTALLED"
print "Installed $INSTALLED"
