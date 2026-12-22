#!/bin/sh
# Installs Ciphwren DAV on Linux or macOS from its GitHub releases (the latest one), or updates it: downloads the
# program for this computer, checks its checksum, puts it in ~/.local/bin and starts it now and at every login (a
# systemd user service on Linux, a launchd agent on macOS; macOS also gets ciphwren-dav.app in ~/Applications).
# Needs curl and sha256sum (or shasum); nothing is built. For Windows there's get.ps1.
#
#   curl -fsSL https://raw.githubusercontent.com/ciphwren/ciphwren-dav/master/get.sh | sh
#   curl -fsSL .../get.sh | VERSION=0.38.1 sh        # a given version
#   curl -fsSL .../get.sh | FORCE=1 sh               # install it again even when it's that version already
#   curl -fsSL .../get.sh | SERVICE=no sh            # don't start it at login: start it yourself
#   curl -fsSL .../get.sh | BIN_DIR=/opt/bin sh      # put the program elsewhere
#   curl -fsSL .../get.sh | sh -s -- --uninstall     # remove the program and its autostart (keeps your data)
#
# RELEASES (default: this repository's releases on GitHub) is where the files are downloaded from,
# VERSION's files being in RELEASES/download/vVERSION/.
set -eu

# All in a function that's only called at the end, so that nothing runs if the download of this
# script breaks off
main() {
    [ -n "${HOME:-}" ] || fail "HOME isn't set"
    releases="${RELEASES:-https://github.com/ciphwren/ciphwren-dav/releases}"
    bin_dir="${BIN_DIR:-$HOME/.local/bin}"
    bin="$bin_dir/ciphwren-dav"
    url="http://localhost:37358/"
    os="$(uname -s)"
    case "$os" in
        Linux)
            unit_dir="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
            unit="$unit_dir/ciphwren-dav.service"
            data_dir="${XDG_DATA_HOME:-$HOME/.local/share}/ciphwren-dav"
            ;;
        Darwin)
            label="com.ciphwren.ciphwren-dav"
            plist="$HOME/Library/LaunchAgents/$label.plist"
            app="$HOME/Applications/ciphwren-dav.app"
            data_dir="$HOME/Library/Application Support/ciphwren-dav"
            ;;
        *) fail "This installer is for Linux and macOS. For Windows, see https://github.com/ciphwren/ciphwren-dav#windows" ;;
    esac

    if [ "${1:-}" = "--uninstall" ]; then
        uninstall
        exit 0
    fi
    [ -z "${1:-}" ] || fail "Unknown option $1 (there is --uninstall)"

    case "$os/$(uname -m)" in
        Linux/x86_64 | Linux/amd64) asset="linux-amd64-ciphwren-dav" ;;
        Linux/aarch64 | Linux/arm64) asset="linux-arm64-ciphwren-dav" ;;
        Darwin/arm64) asset="mac-arm64-ciphwren-dav.zip" ;;
        Darwin/*) fail "There's no Ciphwren DAV program for Intel Macs; see https://github.com/ciphwren/ciphwren-dav#python-virtual-environment-linux-bsd-and-macos" ;;
        *) fail "There's no Ciphwren DAV program for $(uname -m) computers" ;;
    esac
    command -v curl >/dev/null 2>&1 || fail "Missing curl, it's needed to install Ciphwren DAV"
    if command -v sha256sum >/dev/null 2>&1; then
        sha256="sha256sum"
    elif command -v shasum >/dev/null 2>&1; then
        sha256="shasum -a 256"
    else
        fail "Missing sha256sum, it's needed to check the download"
    fi

    version="${VERSION:-}"
    if [ -z "$version" ]; then
        # The latest release's page redirects to its tag (this needs no API, which has rate limits)
        latest="$(curl -fsSLI -o /dev/null -w '%{url_effective}' "$releases/latest")" ||
            fail "Couldn't find the latest release at $releases"
        version="${latest##*/tag/}"
        [ "$version" != "$latest" ] || fail "There's no release at $releases yet"
    fi
    version="${version#v}"
    case "$version" in
        *[!A-Za-z0-9._-]* | "") fail "\"$version\" isn't a version" ;;
    esac

    if [ -x "$bin" ] && [ "${FORCE:-0}" != "1" ] &&
        "$bin" --version 2>/dev/null | grep -qxF "Ciphwren DAV version:  $version"; then
        echo "Ciphwren DAV $version is installed already (FORCE=1 installs it again)"
        exit 0
    fi

    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT INT TERM
    echo "Downloading Ciphwren DAV $version ($asset)"
    curl -fsSL -o "$tmp/$asset" "$releases/download/v$version/$asset" ||
        fail "Couldn't download $asset from $releases"
    curl -fsSL -o "$tmp/SHA256SUMS" "$releases/download/v$version/SHA256SUMS" ||
        fail "Couldn't download its checksums, SHA256SUMS"
    expected="$(awk -v f="$asset" '$2 == f || $2 == "*" f { print $1 }' "$tmp/SHA256SUMS")"
    actual="$(cd "$tmp" && $sha256 "$asset" | cut -d ' ' -f 1)"
    [ -n "$expected" ] && [ "$expected" = "$actual" ] ||
        fail "The download doesn't match its checksum, it wasn't installed"

    if [ "$os" = "Darwin" ]; then
        mkdir "$tmp/unpacked"
        ditto -x -k "$tmp/$asset" "$tmp/unpacked"
        [ -f "$tmp/unpacked/ciphwren-dav" ] && [ -d "$tmp/unpacked/ciphwren-dav.app" ] ||
            fail "The download isn't a release of Ciphwren DAV"
        new="$tmp/unpacked/ciphwren-dav"
    else
        new="$tmp/$asset"
    fi
    chmod 755 "$new"
    "$new" --version >/dev/null 2>&1 || fail "The downloaded program doesn't start on this computer"

    autostart=no
    if [ "${SERVICE:-yes}" != "no" ]; then
        if [ "$os" = "Darwin" ] || have_systemd; then
            autostart=yes
        fi
    fi
    # Our own copy is stopped and restarted below; anything else on the port would make it fail
    if [ "$autostart" = "yes" ]; then
        stop_autostart
        for _ in 1 2 3 4 5 6 7 8 9 10; do
            answers || break
            sleep 1
        done
        ! answers || fail "Something already answers on $url (a ciphwren-dav started by hand?); stop it and run this again"
    fi

    mkdir -p "$bin_dir"
    # Next to the old one first, then renamed over it: a running copy keeps its file
    mv "$new" "$bin.new"
    mv "$bin.new" "$bin"
    echo "Installed $bin"
    if [ "$os" = "Darwin" ]; then
        mkdir -p "$HOME/Applications"
        rm -rf "$app"
        mv "$tmp/unpacked/ciphwren-dav.app" "$app"
        echo "Installed $app"
    fi

    if [ "$autostart" = "yes" ]; then
        start_autostart
        if wait_for_server; then
            echo
            echo "Open $url to add your Ciphwren account, then set up your apps:"
            echo "https://github.com/ciphwren/ciphwren-dav#setting-up-clients"
        else
            if [ "$os" = "Darwin" ]; then
                echo "It didn't answer on $url yet; run it by hand to see why: $bin -D" >&2
            else
                echo "It didn't answer on $url yet; see: journalctl --user -u ciphwren-dav" >&2
            fi
        fi
    else
        echo
        echo "Start it with: $bin"
        echo "then open $url to add your Ciphwren account."
    fi

    case ":$PATH:" in
        *":$bin_dir:"*) ;;
        *) echo "($bin_dir isn't in your PATH: on the command line, use its full path, $bin)" ;;
    esac
    echo "To update it later, run this installer again. To remove it: curl ... | sh -s -- --uninstall"
}

start_autostart() {
    if [ "$os" = "Darwin" ]; then
        mkdir -p "$(dirname "$plist")"
        cat > "$plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$label</string>
    <key>Program</key>
    <string>$(xml_escape "$bin")</string>
    <key>RunAtLoad</key>
    <true/>
    <key>WorkingDirectory</key>
    <string>/</string>
    <key>KeepAlive</key>
    <dict>
        <key>SuccessfulExit</key>
        <false/>
    </dict>
    <key>ThrottleInterval</key>
    <integer>30</integer>
</dict>
</plist>
EOF
        # bootout returns before the job is gone; bootstrap fails until it is
        for _ in 1 2 3 4 5 6 7 8 9 10; do
            launchctl bootstrap "gui/$(id -u)" "$plist" 2>/dev/null && break
            sleep 1
        done
        launchctl print "gui/$(id -u)/$label" >/dev/null 2>&1 || fail "Couldn't start the launchd agent $plist"
        echo "Started it as a launchd agent; it also starts at every login"
    else
        mkdir -p "$unit_dir"
        # systemd reads % as a specifier and \ and " inside quotes
        exec_path="$(printf '%s' "$bin" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/%/%%/g')"
        cat > "$unit" <<EOF
[Unit]
Description=Ciphwren DAV: CalDAV and CardDAV for an Etebase account

[Service]
Type=simple
ExecStart="$exec_path"

[Install]
WantedBy=default.target
EOF
        systemctl --user daemon-reload
        systemctl --user enable --quiet ciphwren-dav.service
        systemctl --user restart ciphwren-dav.service
        echo "Started it as a systemd user service; it also starts at every login"
    fi
}

stop_autostart() {
    if [ "$os" = "Darwin" ]; then
        launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
    elif have_systemd; then
        systemctl --user stop ciphwren-dav.service 2>/dev/null || true
    fi
}

uninstall() {
    # The program is where the autostart says, which may be another BIN_DIR than this time's
    installed=""
    if [ "$os" = "Darwin" ]; then
        if [ -f "$plist" ]; then
            installed="$(sed -n '/<key>Program<\/key>/{n;s/.*<string>\(.*\)<\/string>.*/\1/p;}' "$plist" |
                sed -e 's/&lt;/</g' -e 's/&gt;/>/g' -e 's/&amp;/\&/g')"
            stop_autostart
            rm -f "$plist"
            echo "Removed the launchd agent"
        fi
        if [ -d "$app" ]; then
            rm -rf "$app"
            echo "Removed $app"
        fi
    elif [ -f "$unit" ]; then
        installed="$(sed -n 's/^ExecStart="\(.*\)"$/\1/p' "$unit" | sed -e 's/%%/%/g' -e 's/\\"/"/g' -e 's/\\\\/\\/g')"
        if have_systemd; then
            systemctl --user disable --now --quiet ciphwren-dav.service 2>/dev/null || true
        fi
        rm -f "$unit"
        if have_systemd; then
            systemctl --user daemon-reload 2>/dev/null || true
        fi
        echo "Removed the systemd service"
    fi
    removed=no
    for file in "$installed" "$bin"; do
        if [ -n "$file" ] && [ -f "$file" ]; then
            rm -f "$file"
            echo "Removed $file"
            removed=yes
        fi
    done
    [ "$removed" = "yes" ] || echo "There was no ciphwren-dav program in $bin_dir"
    echo "Your accounts and cache are kept in ${CIPHWREN_DATA_DIR:-$data_dir}; delete that folder to remove them too."
}

have_systemd() {
    command -v systemctl >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1
}

xml_escape() {
    printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'
}

# Whether the management page answers, over https once it has made its certificate for macOS apps
answers() {
    curl -fsk -o /dev/null "$url.web/" 2>/dev/null || curl -fsk -o /dev/null "https://localhost:37358/.web/" 2>/dev/null
}

wait_for_server() {
    for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30; do
        answers && return 0
        sleep 1
    done
    return 1
}

fail() {
    echo "$*" >&2
    exit 1
}

main "$@"
