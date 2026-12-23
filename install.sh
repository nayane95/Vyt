#!/bin/sh
# Installs or updates Vyt from the latest GitHub release:
#
#   curl -fsSL https://raw.githubusercontent.com/nayane95/Vyt/main/install.sh | sh
#
# Vyt isn't notarized, and a browser download gets macOS's quarantine flag, which makes Gatekeeper block
# the first launch. curl doesn't add that flag, so Vyt installed this way just opens. Run it again to update.
# VYT_DEST installs somewhere other than /Applications.
set -eu

# The GitHub repository releases come from.
repo=https://github.com/nayane95/Vyt

fail() {
    printf 'Vyt: %s\n' "$1" >&2
    exit 1
}

# Downloads $1 to $2. GitHub answers 404 for releases/latest until the first release is published.
download() {
    status=$(curl -sSL -o "$2" -w '%{http_code}' "$1") || fail "couldn't reach GitHub. Check your connection and try again."
    [ "$status" != 404 ] || fail "there's no Vyt release to install yet ($repo/releases)."
    [ "$status" = 200 ] || fail "the download failed (HTTP $status). Try again in a minute."
}

# Everything runs from main, called on the last line, so a half-downloaded script does nothing.
main() {
    [ "$(uname -s)" = Darwin ] || fail "Vyt is a macOS app."

    # Standard (non-admin) accounts can't write to /Applications; use ~/Applications instead.
    dest=${VYT_DEST:-/Applications}
    if [ -z "${VYT_DEST:-}" ] && [ ! -w /Applications ]; then
        dest="$HOME/Applications"
    fi
    mkdir -p "$dest"
    [ -w "$dest" ] || fail "can't write to $dest."
    app="$dest/Vyt.app"

    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT

    echo "Downloading Vyt…"
    base=$repo/releases/latest/download
    download "$base/Vyt.zip" "$tmp/Vyt.zip"
    download "$base/Vyt.zip.sha256" "$tmp/Vyt.zip.sha256"
    (cd "$tmp" && shasum -a 256 -c Vyt.zip.sha256 >/dev/null 2>&1) || fail "the download didn't match its checksum."
    ditto -x -k "$tmp/Vyt.zip" "$tmp/new"
    [ -d "$tmp/new/Vyt.app" ] || fail "the download didn't contain Vyt.app."

    # The app says which macOS it needs, so this check follows each release.
    need=$(/usr/libexec/PlistBuddy -c "Print :LSMinimumSystemVersion" "$tmp/new/Vyt.app/Contents/Info.plist" 2>/dev/null) || need=0
    [ "$(sw_vers -productVersion | cut -d. -f1)" -ge "${need%%.*}" ] || fail "this version of Vyt needs macOS ${need%%.*} or later."

    # Quit only the copy being replaced: anchored, so nothing that merely mentions its path matches.
    # -a: when Vyt updates itself it's this script's parent, and pgrep leaves its ancestors out otherwise.
    running="^$app/Contents/MacOS/Vyt\$"
    if pgrep -af "$running" >/dev/null; then
        echo "Quitting Vyt…"
        pkill -af "$running" || true
        i=0
        while pgrep -af "$running" >/dev/null && [ "$i" -lt 50 ]; do
            sleep 0.2
            i=$((i + 1))
        done
    fi

    # Swap: the old copy goes into the temp folder (removed on exit), put back if the move fails.
    [ -e "$app" ] && mv "$app" "$tmp/old.app"
    if ! mv "$tmp/new/Vyt.app" "$app"; then
        [ -e "$tmp/old.app" ] && mv "$tmp/old.app" "$app"
        fail "couldn't move Vyt.app into $dest."
    fi

    version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app/Contents/Info.plist" 2>/dev/null || true)
    echo "Installed Vyt ${version:+v$version }to $dest"
    open "$app"
}

main "$@"
