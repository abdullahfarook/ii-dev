#!/usr/bin/env python3
"""score-wav.py FILE.wav [model]: highest wake word score in a WAV (any rate, mono is used). Offline, no mic."""
import sys, wave, numpy as np
from openwakeword.model import Model
w = wave.open(sys.argv[1]); rate = w.getframerate()
x = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16)
if w.getnchannels() > 1: x = x[::w.getnchannels()]
if rate != 16000: x = np.interp(np.arange(0, len(x), rate / 16000), np.arange(len(x)), x).astype(np.int16)
x = np.concatenate([np.zeros(16000, np.int16), x, np.zeros(16000, np.int16)])
name = sys.argv[2] if len(sys.argv) > 2 else "hey_jarvis"
sys.path.insert(0, __file__.rsplit("/test/", 1)[0])
import importlib.util
spec = importlib.util.spec_from_file_location("va", __file__.rsplit("/test/", 1)[0] + "/voice-assistant.py")
va = importlib.util.module_from_spec(spec); spec.loader.exec_module(va)
m = Model(wakeword_model_paths=[va.model_path(name)])
best = max(max(m.predict(x[i:i + 1280]).values()) for i in range(0, len(x) - 1280, 1280))
print(f"{sys.argv[1]}: best score {best:.2f}")
