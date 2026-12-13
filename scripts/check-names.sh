#!/usr/bin/env bash
# Naming check: no links to EteSync's hosted services (etesync.com, etebase.com and subdomains).
# EteSync is allowed only as attribution (copyright, the README fork notice, github.com/etesync links,
# changelog history). Deliberate exceptions go in .names-allow as `path:regex` lines (# comments).
set -u
cd "$(git rev-parse --show-toplevel)" || exit 2

pattern='(^|[^a-z0-9.-])([a-z0-9-]+\.)*(etesync|etebase)\.com'
allow=.names-allow
hits=$(mktemp)
trap 'rm -f "$hits"' EXIT

# git ls-files -s marks submodules with mode 160000; skip them and the paths that keep history.
git ls-files -s -z | tr '\0' '\n' | while IFS= read -r line; do
    mode=${line%% *}
    path=${line#*	}
    [ "$mode" = 160000 ] && continue
    case "$path" in
        scripts/check-names.sh) continue ;;
        ChangeLog*|*/ChangeLog*|CHANGELOG*|*/CHANGELOG*|LICENSE*|*/LICENSE*|*.lock|package-lock.json|*/package-lock.json|changelogs/*|*/changelogs/*) continue ;;
    esac
    [ -f "$path" ] || continue
    grep -nIiE "$pattern" -- "$path" 2>/dev/null | while IFS= read -r match; do
        lineno=${match%%:*}
        text=${match#*:}
        if [ -f "$allow" ]; then
            allowed=0
            while IFS= read -r rule; do
                case "$rule" in ''|'#'*) continue ;; esac
                rpath=${rule%%:*}
                rre=${rule#*:}
                if [ "$rpath" = "$path" ] && printf '%s\n' "$text" | grep -qiE -- "$rre"; then
                    allowed=1
                    break
                fi
            done < "$allow"
            [ "$allowed" = 1 ] && continue
        fi
        printf '%s:%s: %s\n' "$path" "$lineno" "$text"
    done
done > "$hits"

if [ -s "$hits" ]; then
    cat "$hits"
    echo "Naming check failed: no links to EteSync's hosted services (etesync.com, etebase.com); EteSync only as attribution. Fix the link, or add a deliberate exception to .names-allow (path:regex)." >&2
    exit 1
fi
echo "Naming check passed."
