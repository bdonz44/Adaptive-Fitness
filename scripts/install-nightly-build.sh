#!/bin/bash
# Sets this Mac to run scripts/nightly-duo-build.sh every 30 minutes while it's awake (it only builds
# when GitHub has something new). Run once from the Adaptive-Fitness folder:
#     ./scripts/install-nightly-build.sh
# To turn it off again:
#     ./scripts/install-nightly-build.sh --remove
set -euo pipefail
cd "$(dirname "$0")/.."
repo=$(pwd)
label="com.bdonz44.hybrid12.nightly"
plist="$HOME/Library/LaunchAgents/$label.plist"

launchctl bootout "gui/$(id -u)/$label" >/dev/null 2>&1 || true
if [ "${1:-}" = "--remove" ]; then
    rm -f "$plist"
    echo "Nightly builds are off."
    exit 0
fi

chmod +x "$repo/scripts/nightly-duo-build.sh" "$repo/scripts/upload-testflight.sh"
mkdir -p "$HOME/Library/LaunchAgents"
cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>$label</string>
    <key>ProgramArguments</key>
    <array><string>/bin/bash</string><string>$repo/scripts/nightly-duo-build.sh</string></array>
    <key>StartInterval</key><integer>1800</integer>
    <key>RunAtLoad</key><true/>
    <key>StandardOutPath</key><string>/tmp/hybrid12-nightly.out</string>
    <key>StandardErrorPath</key><string>/tmp/hybrid12-nightly.out</string>
</dict>
</plist>
PLIST
launchctl bootstrap "gui/$(id -u)" "$plist"
echo "Done. Every 30 minutes while this Mac is awake, if there's something new on GitHub, it builds"
echo "the iPhone Duo version and sends it to TestFlight. Keep the Crucial drive plugged in."
echo "To run it right now as a test:  launchctl kickstart gui/$(id -u)/$label"
echo "To turn it off:                 ./scripts/install-nightly-build.sh --remove"
