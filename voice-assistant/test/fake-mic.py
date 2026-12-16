#!/usr/bin/env python3
"""Fake `pw-record` for tests: room hiss + a DC offset, real time, plus clips played on request.
Control file $FAKE_MIC_DIR/ctl = {"id": N, "wav": "name.wav"}: each new id plays that wav once (over the hiss)."""
import json, os, sys, time, wave
import numpy as np
d = os.environ["FAKE_MIC_DIR"]
rng = np.random.default_rng(1)
HISS = float(os.environ.get("FAKE_HISS", "1500"))
def load(p):
    w = wave.open(p); x = np.frombuffer(w.readframes(w.getnframes()), np.int16).astype(np.float32); r = w.getframerate()
    return np.interp(np.arange(0, len(x), r / 16000), np.arange(len(x)), x)
queue, seen = np.zeros(0, np.float32), None
while True:
    try:
        c = json.load(open(d + "/ctl"))
        if c["id"] != seen:
            seen = c["id"]
            if c.get("wav"): queue = np.concatenate([queue, np.zeros(int(16000 * c.get("delay", 0.9)), np.float32), load(os.path.join(d, c["wav"]))])
    except (OSError, ValueError, KeyError):
        pass
    n = 1280
    chunk = rng.normal(0, HISS, n) + 300
    take = min(n, len(queue)); chunk[:take] += queue[:take]; queue = queue[take:]
    try:
        sys.stdout.buffer.write(chunk.clip(-32768, 32767).astype(np.int16).tobytes()); sys.stdout.buffer.flush()
    except BrokenPipeError:
        break
    time.sleep(0.08)
