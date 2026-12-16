#!/usr/bin/env bash
# End-to-end test with no microphone: a fake `pw-record` plays "hey jarvis", a pause, a question, then silence, in real
# time. The real daemon should wake, record the question, transcribe it, ask Claude and notify (no speaking).
# Runs the repo's daemon with its own socket and config (the installed service is not touched). Takes ~40 s and makes one Claude call.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
D="$HOME/.local/share/voice-assistant"; ROOT="$(cd "$(dirname "$0")/.." && pwd)"; T=$(mktemp -d)
say() { echo "$1" | "$D/venv/bin/piper" --model "$D/voices/en_US-lessac-medium.onnx" --output_file "$2" 2>/dev/null; }
say "hey jarvis" "$T/a.wav"; say "what is two plus two" "$T/b.wav"
{ echo "#!$D/venv/bin/python"; cat <<'PY'

import sys, time, wave, numpy as np
def load(p):
    w = wave.open(p); x = np.frombuffer(w.readframes(w.getnframes()), np.int16); r = w.getframerate()
    return np.interp(np.arange(0, len(x), r / 16000), np.arange(len(x)), x).astype(np.int16)
d = sys.argv[0].rsplit("/", 1)[0]
z = lambda s: np.zeros(int(16000 * s), np.int16)
x = np.concatenate([z(3), load(d + "/a.wav"), z(1.2), load(d + "/b.wav"), z(60)])
for i in range(0, len(x) - 1280, 1280):
    sys.stdout.buffer.write(x[i:i + 1280].tobytes()); sys.stdout.buffer.flush(); time.sleep(0.08)
PY
} > "$T/pw-record"
chmod +x "$T/pw-record"
echo '{"voiceAssistant":{"speak":false}}' > "$T/config.json"
PATH="$T:$PATH" VOICE_CONFIG="$T/config.json" VOICE_SOCKET="$T/voice.sock" timeout ${TEST_SECONDS:-50} "$D/venv/bin/python" "$ROOT/voice-assistant.py" 2>&1 | grep -v -i warn &
python3 "$HERE/socket-client.py" "$T/voice.sock" "${TEST_SECONDS:-50}"
wait || true
rm -rf "$T"
