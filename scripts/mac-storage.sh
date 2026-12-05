#!/bin/bash
# Keeps the Mac's own disk free by using the Crucial drive. Runs once a day on its own (from
# nightly-duo-build.sh); you can also run it any time:  ./scripts/mac-storage.sh
#
# What it does:
#   - Deletes caches that rebuild themselves (Xcode build caches, old iPhone support files,
#     simulator caches, Homebrew/Swift/npm/pip download caches).
#   - MOVES (never deletes) Xcode archives older than 7 days and Downloads older than 30 days to
#     the Crucial drive: "Mac Offload" folder, sorted by date. Nothing of yours is ever deleted.
#   - Writes a report and shows a notification with how much was freed.
set -uo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

drive=""
for v in /Volumes/*; do
    case "$(basename "$v" | tr '[:upper:]' '[:lower:]')" in *crucial*|*x6*) drive="$v"; break ;; esac
done
if [ -z "$drive" ]; then echo "Crucial drive not plugged in; nothing moved."; exit 0; fi
if pgrep -f upload-testflight.sh >/dev/null; then echo "A build is running; storage check skipped."; exit 0; fi

offload="$drive/Mac Offload"
mkdir -p "$offload" 2>/dev/null
report="$drive/Hybrid12Build/storage-report.txt"
if ! touch "$report" 2>/dev/null; then
    # No permission to write to the drive from the background: clear caches only, move nothing.
    report="$HOME/Library/Application Support/Hybrid12Build/storage-report.txt"
    mkdir -p "$(dirname "$report")"
    offload=""
fi
free_kb() { df -k / | awk 'NR==2 {print $4}'; }
gb() { awk -v k="$1" 'BEGIN { printf "%.1f GB", k / 1048576 }'; }
before=$(free_kb)
log() { echo "$1" | tee -a "$report"; }
echo "==== $(date)" >> "$report"

remove() {   # caches only: they rebuild themselves
    [ -e "$1" ] || return 0
    log "   cleared $(du -sh "$1" 2>/dev/null | cut -f1)  $1"
    rm -rf "$1"
}
move() {     # your things: moved to the Crucial drive, never deleted
    local src="$1" dest="$2"
    [ -n "$offload" ] || return 0
    mkdir -p "$dest"
    local name; name=$(basename "$src")
    [ -e "$dest/$name" ] && name="$(date +%H%M%S)-$name"
    log "   moved $(du -sh "$src" 2>/dev/null | cut -f1)  $src"
    mv "$src" "$dest/$name" 2>/dev/null || log "   couldn't move $src"
}

# 1. Caches that rebuild themselves.
log "Caches"
for x in "$HOME/Library/Developer/Xcode/DerivedData"/*; do remove "$x"; done
remove "$HOME/Library/Developer/Xcode/Products"
remove "$HOME/Library/Developer/CoreSimulator/Caches"
remove "$HOME/Library/Caches/org.swift.swiftpm"
remove "$HOME/Library/Caches/com.apple.dt.Xcode"
remove "$HOME/Library/Caches/Homebrew"
remove "$HOME/.npm/_cacache"
remove "$HOME/Library/Caches/pip"
command -v brew >/dev/null && brew cleanup -s >/dev/null 2>&1
xcrun simctl delete unavailable >/dev/null 2>&1

# 2. iPhone support files: keep the newest two iOS versions (Xcode re-downloads one if needed).
for dir in "$HOME/Library/Developer/Xcode/iOS DeviceSupport" "$HOME/Library/Developer/Xcode/watchOS DeviceSupport"; do
    [ -d "$dir" ] || continue
    ls -dt "$dir"/*/ 2>/dev/null | tail -n +3 | while read -r old; do remove "${old%/}"; done
done

# 3. Old Xcode archives (already in TestFlight): moved to the drive.
log "Xcode archives over 7 days old"
if [ -d "$HOME/Library/Developer/Xcode/Archives" ]; then
    find "$HOME/Library/Developer/Xcode/Archives" -maxdepth 2 -name "*.xcarchive" -mtime +7 -print0 2>/dev/null |
        while IFS= read -r -d '' a; do move "$a" "$offload/Xcode Archives"; done
fi

# 4. Downloads you haven't touched in 30 days: moved to the drive, sorted by month.
log "Downloads over 30 days old"
if [ -d "$HOME/Downloads" ]; then
    find "$HOME/Downloads" -mindepth 1 -maxdepth 1 -mtime +30 ! -name ".*" ! -iname "whoop*.txt" ! -iname "AuthKey_*" -print0 2>/dev/null |
        while IFS= read -r -d '' f; do move "$f" "$offload/Downloads/$(date -r "$f" +%Y-%m)"; done
fi

after=$(free_kb)
freed=$(( after - before ))
[ "$freed" -lt 0 ] && freed=0
log "Freed $(gb "$freed"). Mac now has $(gb "$after") free. Crucial has $(df -k "$drive" | awk 'NR==2 {printf "%.0f GB", $4/1048576}') free."

# Biggest things still on the Mac, for a look (nothing touched).
log "Biggest folders in your home folder:"
du -sk "$HOME"/* "$HOME/Library/Developer" "$HOME/Library/Caches" 2>/dev/null | sort -n | tail -6 |
    awk '{ printf "   %.1f GB  ", $1/1048576; $1=""; print substr($0,2) }' | tee -a "$report"

if [ "$freed" -gt 1048576 ] || [ "$after" -lt 20971520 ]; then
    osascript -e "display notification \"Freed $(gb "$freed"). Mac has $(gb "$after") free.\" with title \"Mac storage\"" >/dev/null 2>&1 || true
fi
