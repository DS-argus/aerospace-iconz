#!/bin/bash
# Stage and verify first. Retain the previous app until the new process stays up.
set -euo pipefail
umask 077
source_app=${1:?supply a built AeroSpaceIconz.app}
apps="$HOME/Applications"
target="$apps/AeroSpaceIconz.app"
exe="Contents/MacOS/AeroSpaceIconz"
mkdir -p "$apps"
[[ ! -L "$target" && ( ! -e "$target" || -d "$target" ) ]] || {
    echo "Unexpected installation path: $target" >&2; exit 1
}
stage=$(mktemp -d "$apps/.iconz.XXXXXXXX")
old="$stage/previous.app"
was_running=no
replaced=no
success=no

app_pid() {
    local pid
    for pid in $(pgrep -x AeroSpaceIconz || true); do
        if [[ $(ps -p "$pid" -o comm= 2>/dev/null) == "$target/$exe" ]]; then
            echo "$pid"
            return 0
        fi
    done
    return 1
}

cleanup() {
    if [[ $success == no ]]; then
        if [[ $replaced == yes && -d "$target" ]]; then
            mv "$target" "$stage/failed.app" || return
        fi
        if [[ -d "$old" ]]; then
            mv "$old" "$target" || { echo "Recover previous app from $old" >&2; return; }
            echo "Restored $target" >&2
        fi
        if [[ $was_running == yes ]] && ! app_pid >/dev/null; then
            open -g "$target" || echo "Reopen $target manually" >&2
        fi
    fi
    rm -r "$stage"
}
trap cleanup EXIT
trap 'exit 1' INT TERM HUP

ditto "$source_app" "$stage/new.app"
test -x "$stage/new.app/$exe"
codesign --verify --deep --strict "$stage/new.app"
if pid=$(app_pid); then
    was_running=yes
    kill -TERM "$pid"
    for _ in {1..50}; do
        kill -0 "$pid" 2>/dev/null || break
        sleep 0.1
    done
    if app_pid >/dev/null; then echo "Iconz is still running. Install cancelled." >&2; exit 1; fi
fi

config="${XDG_CONFIG_HOME:-$HOME/.config}/aerospace-iconz/config.toml"
if [[ -f "$config" ]]; then
    backups="$HOME/Library/Application Support/AeroSpaceIconz/Backups"
    mkdir -p "$backups"
    backup=$(mktemp -d "$backups/$(date +%Y%m%d-%H%M%S).XXXXXX")
    cp "$config" "$backup/config.toml"
    echo "Settings backup: $backup/config.toml"
fi

if [[ -d "$target" ]]; then mv "$target" "$old"; fi
mv "$stage/new.app" "$target"
replaced=yes
for delay in 0.2 0.5 1; do
    sleep "$delay"
    if ! app_pid >/dev/null; then open -g "$target" || continue; fi
    sleep 0.6
    if pid=$(app_pid); then
        success=yes
        echo "Running $target (pid $pid)"
        exit 0
    fi
done
echo "New Iconz did not start." >&2
exit 1
