#!/bin/bash
# Run by the Mac every night (see install-nightly-build.sh). If there's anything new on GitHub,
# builds Hybrid 12 with this Mac's Xcode 27 (fills the iPhone Duo's inner screen) and uploads it
# to TestFlight. Does nothing when nothing changed or the Crucial drive isn't plugged in.
set -uo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

cd "$(dirname "$0")/.." || exit 1
notify() { osascript -e "display notification \"$1\" with title \"Hybrid 12 build\"" >/dev/null 2>&1 || true; }

drive=""
for v in /Volumes/*; do
    case "$(basename "$v" | tr '[:upper:]' '[:lower:]')" in *crucial*|*x6*) drive="$v"; break ;; esac
done
if [ -z "$drive" ]; then echo "$(date): Crucial drive not plugged in; skipped."; exit 0; fi
work="$drive/Hybrid12Build"
mkdir -p "$work" 2>/dev/null
# Without permission to write to the drive (macOS privacy), keep the log and notes on the Mac.
if ! touch "$work/.write-test" 2>/dev/null; then
    work="$HOME/Library/Application Support/Hybrid12Build"
    mkdir -p "$work"
fi
rm -f "$work/.write-test"
log="$work/nightly.log"
exec >>"$log" 2>&1
echo "==== $(date)"

# Once a day: keep the Mac's disk free by using the Crucial drive.
if [ "$(cat "$work/storage-last" 2>/dev/null)" != "$(date +%F)" ]; then
    date +%F > "$work/storage-last"
    ./scripts/mac-storage.sh || true
fi

git fetch --quiet origin main || { echo "Couldn't reach GitHub."; exit 0; }
latest=$(git rev-parse origin/main)
last=$(cat "$work/last-nightly-commit" 2>/dev/null || true)
if [ "$latest" = "$last" ]; then echo "Nothing new since the last build."; exit 0; fi

git checkout --quiet main && git merge --quiet --ff-only origin/main || { echo "Couldn't update the folder (local changes?)."; notify "Couldn't update the app folder. Ask Claude."; exit 1; }

if ./scripts/upload-testflight.sh; then
    echo "$latest" > "$work/last-nightly-commit"
    notify "New build uploaded. It's in TestFlight in about 10-30 minutes."
else
    notify "Tonight's build failed. Log: Hybrid12Build/nightly.log on the Crucial drive."
    exit 1
fi
