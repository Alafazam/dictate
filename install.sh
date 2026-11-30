#!/usr/bin/env bash
# Install dictate: link it into ~/.local/bin, bind the shortcut, and stop Handy from running in the background.
# Handy stays installed: dictate uses its CLI (`handy --transcribe-file`) as the offline fallback.
#   ./install.sh                         # Ctrl+Space
#   DICTATE_HOTKEY='<Super><Alt>d' ./install.sh
#   ./install.sh --uninstall             # shortcut back to Handy, Handy autostart back on
set -euo pipefail
cd "$(dirname "$0")"
HOTKEY="${DICTATE_HOTKEY:-<Control>space}"
BIN="$HOME/.local/bin/dictate"
KB=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/dictate/
CK="org.gnome.settings-daemon.plugins.media-keys.custom-keybinding:$KB"
HANDY_KB=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/handy/
AUTOSTART="$HOME/.config/autostart/handy.desktop"

# set_bindings ADD REMOVE: add/remove custom-keybinding paths in GNOME's list
set_bindings() {
  python3 - "$1" "$2" <<'PY'
import ast, subprocess, sys
key = ["gsettings", "get", "org.gnome.settings-daemon.plugins.media-keys", "custom-keybindings"]
cur = ast.literal_eval(subprocess.check_output(key).decode().replace("@as ", ""))
add, rem = sys.argv[1], sys.argv[2]
new = [p for p in cur if p != rem] + ([add] if add and add not in cur else [])
if new != cur:
    subprocess.run(["gsettings", "set", *key[2:], str(new)], check=True)
PY
}

if [[ "${1:-}" == "--uninstall" ]]; then
  "$BIN" cancel 2>/dev/null || true
  rm -f "$BIN"
  set_bindings "$HANDY_KB" "$KB"
  gsettings reset-recursively "$CK" 2>/dev/null || true
  printf '[Desktop Entry]\nType=Application\nName=Handy\nExec=handy --start-hidden\nX-GNOME-Autostart-enabled=true\n' > "$AUTOSTART"
  (setsid handy --start-hidden >/dev/null 2>&1 &)
  echo "Uninstalled: shortcut back on Handy, Handy starts at login again."
  exit 0
fi

for cmd in pw-record ffmpeg wl-copy wl-paste ydotool python3 notify-send; do
  command -v "$cmd" >/dev/null || { echo "missing: $cmd"; exit 1; }
done
command -v handy >/dev/null || echo "note: handy not found, so there is no offline fallback"

mkdir -p "$(dirname "$BIN")"
ln -sf "$PWD/dictate" "$BIN"
echo "linked $BIN"

# GNOME runs custom shortcuts without ~/.local/bin on PATH in some sessions: use the full path.
set_bindings "$KB" "$HANDY_KB"
gsettings set "$CK" name 'Dictation (dictate)'
gsettings set "$CK" command "$BIN toggle"
gsettings set "$CK" binding "$HOTKEY"
echo "shortcut: $HOTKEY -> dictate toggle (Handy's shortcut removed)"

# Handy no longer needs to run all the time (it was transcribing every dictation locally).
rm -f "$AUTOSTART"
pkill -x handy 2>/dev/null && echo "stopped Handy (kept installed for the offline fallback)" || true
"$BIN" status
