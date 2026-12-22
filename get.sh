#!/bin/sh
# Installs Ciphwren DAV on Linux from its GitHub releases (the latest one), or updates it: downloads the
# program for this computer, checks its checksum, puts it in ~/.local/bin and, with systemd, starts it now
# and at every login as a user service. Needs curl and sha256sum (or shasum); nothing is built.
#
#   curl -fsSL https://raw.githubusercontent.com/ciphwren/ciphwren-dav/master/get.sh | sh
#   curl -fsSL .../get.sh | VERSION=0.38.1 sh        # a given version
#   curl -fsSL .../get.sh | FORCE=1 sh               # install it again even when it's that version already
#   curl -fsSL .../get.sh | SERVICE=no sh            # no systemd service: start it yourself
#   curl -fsSL .../get.sh | BIN_DIR=/opt/bin sh      # put the program elsewhere
#   curl -fsSL .../get.sh | sh -s -- --uninstall     # remove the program and the service (keeps your data)
#
# RELEASES (default: this repository's releases on GitHub) is where the files are downloaded from,
# VERSION's files being in RELEASES/download/vVERSION/.
set -eu

# All in a function that's only called at the end, so that nothing runs if the download of this
# script breaks off
main() {
    releases="${RELEASES:-https://github.com/ciphwren/ciphwren-dav/releases}"
    bin_dir="${BIN_DIR:-$HOME/.local/bin}"
    bin="$bin_dir/ciphwren-dav"
    unit_dir="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
    unit="$unit_dir/ciphwren-dav.service"
    url="http://localhost:37358/"

    if [ "${1:-}" = "--uninstall" ]; then
        uninstall
        exit 0
    fi
    [ -z "${1:-}" ] || fail "Unknown option $1 (there is --uninstall)"

    [ "$(uname -s)" = "Linux" ] ||
        fail "This installer is for Linux. For macOS and Windows, see https://github.com/ciphwren/ciphwren-dav#getting-started"
    case "$(uname -m)" in
        x86_64 | amd64) asset="linux-amd64-ciphwren-dav" ;;
        aarch64 | arm64) asset="linux-arm64-ciphwren-dav" ;;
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
        "$bin" --version 2>/dev/null | grep -qx "Ciphwren DAV version:  $version"; then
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
    chmod 755 "$tmp/$asset"
    "$tmp/$asset" --version >/dev/null 2>&1 || fail "The downloaded program doesn't start on this computer"

    mkdir -p "$bin_dir"
    # Next to the old one first, then renamed over it: a running copy keeps its file
    mv "$tmp/$asset" "$bin.new"
    mv "$bin.new" "$bin"
    echo "Installed $bin"

    if [ "${SERVICE:-yes}" != "no" ] && have_systemd; then
        mkdir -p "$unit_dir"
        cat > "$unit" <<EOF
[Unit]
Description=Ciphwren DAV: CalDAV and CardDAV for an Etebase account

[Service]
Type=simple
ExecStart="$bin"

[Install]
WantedBy=default.target
EOF
        systemctl --user daemon-reload
        systemctl --user enable --quiet ciphwren-dav.service
        systemctl --user restart ciphwren-dav.service
        echo "Started it as a systemd user service; it also starts at every login"
        if wait_for_server; then
            echo
            echo "Open $url to add your Ciphwren account, then set up your apps:"
            echo "https://github.com/ciphwren/ciphwren-dav#setting-up-clients"
        else
            echo "It didn't answer on $url yet; see: journalctl --user -u ciphwren-dav" >&2
        fi
    else
        echo
        echo "Start it with: $bin"
        echo "then open $url to add your Ciphwren account."
    fi

    case ":$PATH:" in
        *":$bin_dir:"*) ;;
        *) echo "($bin_dir isn't in your PATH: run it with its full path, $bin)" ;;
    esac
    echo "To update it later, run this installer again. To remove it: curl ... | sh -s -- --uninstall"
}

uninstall() {
    if [ -f "$unit" ]; then
        if have_systemd; then
            systemctl --user disable --now --quiet ciphwren-dav.service 2>/dev/null || true
        fi
        rm -f "$unit"
        if have_systemd; then
            systemctl --user daemon-reload 2>/dev/null || true
        fi
        echo "Removed the systemd service"
    fi
    if [ -f "$bin" ]; then
        rm -f "$bin"
        echo "Removed $bin"
    else
        echo "Ciphwren DAV isn't installed in $bin_dir"
    fi
    echo "Your accounts and cache are kept in ${CIPHWREN_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/ciphwren-dav}; delete that folder to remove them too."
}

have_systemd() {
    command -v systemctl >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1
}

wait_for_server() {
    for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
        curl -fs -o /dev/null "$url.web/" 2>/dev/null && return 0
        sleep 1
    done
    return 1
}

fail() {
    echo "$*" >&2
    exit 1
}

main "$@"
