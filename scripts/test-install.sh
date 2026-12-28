#!/bin/bash
# Test the real file swap with a private HOME and no interaction with running apps.
set -eu
sandbox=$(mktemp -d)
trap 'rm -r "$sandbox"' EXIT
export HOME="$sandbox/test user" XDG_CONFIG_HOME="$sandbox/settings"
target="$HOME/Applications/AeroSpaceIconz.app"
sourceApp="$sandbox/app"
mkdir -p "$target" "$sourceApp/Contents/MacOS" "$sandbox/bin" "$XDG_CONFIG_HOME/aerospace-iconz"
touch "$target/original" "$sourceApp/Contents/MacOS/AeroSpaceIconz"
chmod +x "$sourceApp/Contents/MacOS/AeroSpaceIconz"
echo 'spacing = 0' > "$XDG_CONFIG_HOME/aerospace-iconz/config.toml"
export PATH="$sandbox/bin:$PATH"
cat > "$sandbox/bin/open" <<'STUB'
#!/bin/bash
echo attempt >> "$HOME/attempts"
[[ -e "$HOME/fail" ]] && exit 1
[[ -e "$HOME/attempted" ]] || { touch "$HOME/attempted"; exit 1; }
touch "$HOME/running"
STUB
cat > "$sandbox/bin/pgrep" <<'STUB'
#!/bin/bash
[[ -e "$HOME/running" ]] && echo 999999
STUB
cat > "$sandbox/bin/ps" <<'STUB'
#!/bin/bash
echo "$HOME/Applications/AeroSpaceIconz.app/Contents/MacOS/AeroSpaceIconz"
STUB
printf '#!/bin/bash\ntest ! -e "$HOME/invalid"\n' > "$sandbox/bin/codesign"
chmod +x "$sandbox/bin/"*
touch "$HOME/invalid"
if bash scripts/install.sh "$sourceApp"; then exit 1; fi
test -e "$target/original"
mv "$HOME/invalid" "$HOME/fail"
if bash scripts/install.sh "$sourceApp"; then exit 1; fi
test -e "$target/original"
mv "$HOME/fail" "$HOME/done"
bash scripts/install.sh "$sourceApp"
test -x "$target/Contents/MacOS/AeroSpaceIconz"
test -f "$HOME/running"
test "$(cat "$HOME/Library/Application Support/AeroSpaceIconz/Backups/"*/config.toml |head -1)" = "spacing = 0"
echo 'Verified signature rejection, rollback, transient launch recovery and settings backup.'
