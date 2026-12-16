#!/usr/bin/env bash
# Installs the voice assistant for this user (no root): venv, models, scripts, systemd user service, and the ii parts
# (Settings -> Voice page, the bar pill, the config object). Idempotent.
#   ./install.sh              install / update; restarts the daemon if it runs
#   ./install.sh --enable     also enable it at login and start it now
#   ./install.sh --uninstall  stop the daemon and remove the service (keeps models in ~/.local/share/voice-assistant)
# The ii parts need the shell restarted to load:  qs -c ii kill; nohup qs -c ii >/dev/null 2>&1 & disown
set -euo pipefail
REPO="$(cd "$(dirname "$0")" && pwd)"
D="$HOME/.local/share/voice-assistant"
Q="$HOME/.config/quickshell/ii"
UNIT="$HOME/.config/systemd/user/voice-assistant.service"
CONFIG="$HOME/.config/illogical-impulse/config.json"
if [ "${1:-}" = --uninstall ]; then
    systemctl --user disable --now voice-assistant 2>/dev/null || true
    rm -f "$UNIT"; systemctl --user daemon-reload
    echo "Removed the service. Files stay in $D (delete it to free ~1 GB). The ii pill and Settings page stay (harmless)."; exit 0
fi
BACKUP="$HOME/backups/voice-assistant/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACKUP/ii/modules/common" "$BACKUP/ii/modules/ii/bar" "$D/voices" "$(dirname "$UNIT")" "$HOME/.config/voice-assistant"
for f in "$UNIT" "$CONFIG" "$HOME/.config/voice-assistant/env" "$D"/*.py; do [ -e "$f" ] && cp "$f" "$BACKUP/"; done
for f in settings.qml modules/common/Config.qml modules/ii/bar/Media.qml; do cp "$Q/$f" "$BACKUP/ii/$f"; done
echo "Backed up to $BACKUP"
command -v uv >/dev/null || { echo "uv is needed (pacman -S uv)"; exit 1; }
[ -x "$D/venv/bin/python" ] || uv venv --python 3.12 "$D/venv"
uv pip install --python "$D/venv/bin/python" -q openwakeword onnxruntime numpy scikit-learn faster-whisper piper-tts
# speech model + voice (skipped when already there; the multi-speaker training voice downloads on first training)
"$D/venv/bin/python" - "$D" <<'PY'
import sys; from faster_whisper import WhisperModel
WhisperModel("base.en", device="cpu", compute_type="int8", download_root=sys.argv[1] + "/models/whisper")
PY
V="$D/voices/en_US-lessac-medium.onnx"
for f in "$V" "$V.json"; do
    [ -s "$f" ] || curl -fsSL -o "$f" "https://huggingface.co/rhasspy/piper-voices/resolve/main/en/en_US/lessac/medium/$(basename "$f")"
done
install -m755 "$REPO/voice-assistant.py" "$REPO/voice-ask.py" "$REPO/voice-train.py" "$D/"
install -m644 "$REPO/va_config.py" "$REPO/va_chat.py" "$D/"
install -m644 "$REPO/voice-assistant.service" "$UNIT"
# settings moved into ii (Settings -> Voice): carry the old env file's microphone over, once
python3 - "$CONFIG" "$HOME/.config/voice-assistant/env" <<'PY'
import json, os, sys, tempfile
cfg_path, env_path = sys.argv[1:3]
cfg = json.load(open(cfg_path)) if os.path.exists(cfg_path) else {}
if "voiceAssistant" not in cfg:
    va = {}
    if os.path.exists(env_path):
        for line in open(env_path):
            if line.startswith("VOICE_SOURCE=") and line.strip() != "VOICE_SOURCE=":
                va["micSource"] = line.split("=", 1)[1].strip()
    cfg["voiceAssistant"] = va
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(cfg_path)); os.close(fd)
    json.dump(cfg, open(tmp, "w"), indent=2); os.replace(tmp, cfg_path)
    print("config.json: added voiceAssistant", va)
PY
install -m644 "$REPO/env.example" "$HOME/.config/voice-assistant/env"     # only debug switches live there now
python3 "$REPO/patch-ii.py" "$Q"

# quick AI chat shortcut (idempotent): Super+Ctrl+A
KB="$HOME/.config/hypr/custom/keybinds.lua"
if [ -f "$KB" ] && ! grep -q quickChatToggle "$KB"; then
  printf '\n-- ii-dev/voice-assistant: quick AI chat in the bar (text box over the media widget)\nhl.bind("SUPER + CTRL + A", hl.dsp.global("quickshell:searchToggleReleaseInterrupt"))\nhl.bind("SUPER + CTRL + A", hl.dsp.global("quickshell:quickChatToggle"), { description = "Shell: Quick AI chat" })\n' >> "$KB"
fi
systemctl --user daemon-reload
if [ "${1:-}" = --enable ]; then systemctl --user enable --now voice-assistant; echo "Enabled and started."
elif systemctl --user is-active -q voice-assistant; then systemctl --user restart voice-assistant; echo "Daemon restarted."
else echo "Installed. Start it with: systemctl --user enable --now voice-assistant (or ./install.sh --enable)"; fi
echo "Restart the shell to load the new Settings page and bar pill: qs -c ii kill; nohup qs -c ii >/dev/null 2>&1 & disown"
