#!/usr/bin/env python3
"""Trains a phrase with a fake microphone (speaker 777 of the synthetic voices plays "the user"), then scores held-out
voices and other phrases with the trained model. No real mic, no Claude calls. ~2 min.
Run with the venv's python:  ~/.local/share/voice-assistant/venv/bin/python test/train-test.py"""
import json, os, random, shutil, subprocess, sys, tempfile, wave
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE)
sys.path.insert(0, ROOT)
T = tempfile.mkdtemp(prefix="train-test-"); os.makedirs(T + "/bin")
env = dict(os.environ, FAKE_MIC_DIR=T, VOICE_CUSTOM_DIR=T + "/custom", PATH=f"{T}/bin:" + os.environ["PATH"], PYTHONWARNINGS="ignore")
open(T + "/bin/pw-record", "w").write(f"#!/bin/sh\nexec {sys.executable} {HERE}/fake-mic.py\n"); os.chmod(T + "/bin/pw-record", 0o755)
os.environ.update(env)
import importlib.util
spec = importlib.util.spec_from_file_location("vt", ROOT + "/voice-train.py"); vt = importlib.util.module_from_spec(spec); spec.loader.exec_module(vt)
import va_config
vt.ensure_voice(); S = vt.Synth(); rng = random.Random(99)

def wav(name, text, speaker, level=0.35, ls=None):
    a = S.say(text, random.Random(speaker), speaker)
    a = a / np.abs(a).max() * 32768 * level
    with wave.open(f"{T}/{name}.wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(16000); w.writeframes(a.astype(np.int16).tobytes())
    return a.astype(np.int16)

PHRASE = os.environ.get("PHRASE", "hello AI")
wav("phrase", PHRASE, 777)
talk = np.concatenate([wav("s%d" % i, t, 777, 0.3) for i, t in enumerate(vt.SENTENCES[:20])])
with wave.open(f"{T}/talk.wav", "wb") as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(16000); w.writeframes(talk.tobytes())

p = subprocess.Popen([sys.executable, ROOT + "/voice-train.py", "train", "--name", "test_phrase", "--phrase", PHRASE, "--takes", "5"],
                     stdout=subprocess.PIPE, text=True, env=env, cwd=ROOT)
ctl = 0; last = None
for line in p.stdout:
    m = json.loads(line)
    key = (m.get("step"), m.get("i"))
    if m["step"] in ("take", "talk") and key != last:
        ctl += 1; json.dump({"id": ctl, "wav": "phrase.wav" if m["step"] == "take" else "talk.wav"}, open(T + "/ctl", "w"))
    if m["step"] not in ("quiet", "take", "talk") or key != last:
        if m["step"] != "synth" or m.get("i", 0) % 90 == 0: print({k: v for k, v in m.items() if k != "level"}, flush=True)
    last = key
p.wait()

# "the user" is speaker 777 in takes AND in the talking, as with a real person. Score held-out voices and other phrases through the real detector class
spec = importlib.util.spec_from_file_location("va", ROOT + "/voice-assistant.py"); va = importlib.util.module_from_spec(spec); spec.loader.exec_module(va)
det = va.Custom(va_config.custom_path("test_phrase"))
def score(a):
    a = np.concatenate([np.zeros(32000, np.int16), a, np.zeros(16000, np.int16)]).astype(np.float32)
    a += np.random.default_rng(5).normal(0, 1500, len(a)) + 300
    a = va.clean(a.clip(-32768, 32767).astype(np.int16)); det.reset()
    return max(det.score(a[i:i + 1280]) for i in range(0, len(a) - 1280, 1280))
print("\nPOSITIVE (should be high):")
for sp in (777, 5, 120, 333, 640, 801):
    print(f"  speaker {sp:3d} {PHRASE!r}: {score(wav('t', PHRASE, sp, 0.4)):.2f}")
print("NEGATIVE (should be low):")
for text in ("hey jarvis", "hello", "okay computer", "what time is it", "play some music please", "hello there my friend", PHRASE.split()[0] + " Alex"):
    print(f"  {text!r}: " + "  ".join(f"spk{sp}={score(wav('t', text, sp, 0.4)):.2f}" for sp in (777, 5, 120)))
if os.environ.get("KEEP"): print("kept", T)
else: shutil.rmtree(T)
