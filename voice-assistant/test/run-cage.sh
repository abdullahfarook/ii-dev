#!/usr/bin/env bash
# Isolated GUI test of the bar pill and the Settings page in `cage` (headless Wayland kiosk): never touches the live
# Hyprland session, its seat, your config.json or your PipeWire. A mock daemon (mock-hub.py) plays the daemon's part.
#   ./run-cage.sh            start (copy of ii patched by patch-ii.py, harness, mock daemon, cage)
#   ./run-cage.sh state LISTENING|thinking|answer|idle|auto   what the mock daemon shows
#   ./run-cage.sh shot FILE.png
#   ./run-cage.sh ipc FUNCTION [ARGS]   call the harness (state, click "Train", type "Hello AI")
#   ./run-cage.sh settings   the real ii Settings window (qs -p settings.qml); flip pages with wtype (see below)
#   ./run-cage.sh stop
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; ROOT="$(dirname "$HERE")"; W="${TEST_DIR:-${TMPDIR:-/tmp}/voice-pill-test}"
export XDG_RUNTIME_DIR=/run/user/1000/qtcage; mkdir -p "$XDG_RUNTIME_DIR" "$W"; chmod 700 "$XDG_RUNTIME_DIR"
C="$W/qscfg"
case "${1:-start}" in
  stop) { [ -f "$W/tick.pid" ] && kill "$(cat "$W/tick.pid")" 2>/dev/null; } || true; pkill -f "ca[g]e -- qs -p $C" || true; pkill -f "mock-hu[b].py" || true; exit 0 ;;
  state) printf '{"state":"%s"}' "${2,,}" > "$W/ctl"; exit 0 ;;
  shot) WAYLAND_DISPLAY=wayland-0 grim "$2"; exit 0 ;;
  ipc) shift; WAYLAND_DISPLAY=wayland-0 qs -p "$C" ipc call t "$@"; exit 0 ;;
esac
pkill -f "ca[g]e -- qs -p $C" || true; pkill -f "mock-hu[b].py" || true; sleep 0.5
rm -rf "$C" "$W/xdg" "$W/va" "$W/custom"; mkdir -p "$C" "$W/xdg/config/illogical-impulse" "$W/xdg/state/quickshell/user" "$W/xdg/cache" "$W/bin" "$W/va" "$W/custom"
cp -a "$HOME/.config/quickshell/ii/." "$C/"
python3 "$ROOT/patch-ii.py" "$C" > "$W/patch.log"
cp "$HERE/harness-shell.qml" "$C/shell.qml"
# cage has no layer-shell: test copy of the quick chat as a normal window (same content, no layer/anchor/margin lines)
python3 - "$C" <<'PY'
import re, sys
c = sys.argv[1]; s = open(c + "/modules/ii/mediaControls/QuickChat.qml").read()
s = s.replace("sourceComponent: PanelWindow {", "sourceComponent: FloatingWindow {")
s = re.sub(r"            margins \{.*?\n            \}\n", "", s, flags=re.S)
s = re.sub(r"^ *(exclusionMode|exclusiveZone|WlrLayershell\.\w+|anchors \{ top: true|mask:).*\n", "", s, flags=re.M)
s = s.replace("Scope {\n    id: root", "Scope {\n    id: root", 1)
open(c + "/modules/ii/mediaControls/QuickChatTest.qml", "w").write(s.replace('target: "quickChat"', 'target: "quickChatTest"').replace('name: "quickChatToggle"', 'name: "quickChatToggleTest"'))
PY
ENTRY=""; [ "${1:-}" = settings ] && ENTRY="/settings.qml"   # ./run-cage.sh settings: the real Settings window instead of the harness
# own copy of the user's settings and theme colours, so nothing real is written
cp "$HOME/.config/illogical-impulse/config.json" "$W/xdg/config/illogical-impulse/config.json"
cp -a "$HOME/.local/state/quickshell/user/generated" "$W/xdg/state/quickshell/user/" 2>/dev/null || true
# training lives in a sandbox: venv of the real install, scripts from the repo, a fake trained word to list
ln -s "$HOME/.local/share/voice-assistant/venv" "$W/va/venv"; ln -s "$HOME/.local/share/voice-assistant/voices" "$W/va/voices"
ln -s "$ROOT/voice-train.py" "$W/va/voice-train.py"; ln -s "$ROOT/va_chat.py" "$W/va/va_chat.py"; ln -s "$ROOT/va_config.py" "$W/va/va_config.py"
echo '{"name":"hello_ai","phrase":"Hello AI","created":"2026-12-16 18:00","recall":0.9,"falseAlarm":0.03,"takes":6}' > "$W/custom/hello_ai.json"
cat > "$W/bin/pactl" <<'SH'
#!/bin/sh
echo '[{"name":"alsa_input.pci-0000_00_1f.3.Mic1__source","description":"Headset Mic (Mic1)"},{"name":"alsa_input.pci-0000_00_1f.3.Mic2__source","description":"Internal Mic array (Mic2)"},{"name":"alsa_output.x.monitor","description":"Monitor"}]'
SH
chmod +x "$W/bin/pactl"
# fake claude: answers with how many earlier messages it was given, so the test can see the history is passed on
cat > "$W/bin/claude" <<'SH'
#!/bin/sh
for a; do last="$a"; done
n=$(printf '%s' "$last" | grep -c '^\(User\|Assistant\): ')
echo "Fake answer. I was given $n earlier messages."
SH
chmod +x "$W/bin/claude"; rm -f "$W/chat.json"
# fake microphone for the trainer: room hiss, and "Hello AI" said again every few seconds
mkdir -p "$W/fm"; echo "Hello AI" | "$HOME/.local/share/voice-assistant/venv/bin/piper" --model "$HOME/.local/share/voice-assistant/voices/en_US-lessac-medium.onnx" --output_file "$W/fm/phrase.wav" >/dev/null 2>&1
printf '#!/bin/sh\nexec %s %s/fake-mic.py\n' "$HOME/.local/share/voice-assistant/venv/bin/python" "$HERE" > "$W/bin/pw-record"; chmod +x "$W/bin/pw-record"
{ [ -f "$W/tick.pid" ] && kill "$(cat "$W/tick.pid")" 2>/dev/null; } || true; (i=0; while true; do i=$((i+1)); echo "{\"id\":$i,\"wav\":\"phrase.wav\"}" > "$W/fm/ctl"; sleep 3.4; done) >/dev/null 2>&1 & echo $! > "$W/tick.pid"
: > "$W/ctl.log"; echo '{"state":"idle"}' > "$W/ctl"
setsid nohup python3 -I "$HERE/mock-hub.py" "$W/voice.sock" "$W/ctl" >/dev/null 2>&1 < /dev/null &
rm -f "$XDG_RUNTIME_DIR"/wayland-0*
env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u DISPLAY \
  PATH="$W/bin:$PATH" FAKE_MIC_DIR="$W/fm" XDG_CONFIG_HOME="$W/xdg/config" XDG_STATE_HOME="$W/xdg/state" XDG_CACHE_HOME="$W/xdg/cache" \
  VOICE_SOCKET="$W/voice.sock" VOICE_CHAT_FILE="$W/chat.json" VOICE_DIR="$W/va" VOICE_CUSTOM_DIR="$W/custom" \
  WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_HEADLESS_OUTPUTS=1 WLR_RENDER_DRM_DEVICE="${WLR_RENDER_DRM_DEVICE:-/dev/dri/renderD128}" \
  setsid nohup cage -- qs -p "$C$ENTRY" > "$W/cage.log" 2>&1 < /dev/null &
echo "started; config $C, log $W/cage.log"
