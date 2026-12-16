#!/usr/bin/env python3
"""Stand-in for the voice assistant daemon, for GUI tests: serves the same socket protocol. Control file CTL holds the
state to show (JSON, re-read each tick): {"state":"listening"} etc; "auto" cycles through everything. Answers the
'meter' command with fake level messages, and logs received commands to CTL.log."""
import json, math, os, socket, sys, threading, time
path, ctl = sys.argv[1], sys.argv[2]
try: os.unlink(path)
except FileNotFoundError: pass
srv = socket.socket(socket.AF_UNIX); srv.bind(path); srv.listen(4)
clients, meters, lock = [], set(), threading.Lock()
def log(s): open(ctl + ".log", "a").write(s + "\n")
def reader(c):
    for line in c.makefile("r"):
        try: m = json.loads(line)
        except ValueError: continue
        log(line.strip())
        with lock:
            if m.get("cmd") == "meter": (meters.add if m["on"] else meters.discard)(c)
    with lock:
        if c in clients: clients.remove(c)
        meters.discard(c)
def accept():
    while True:
        c, _ = srv.accept()
        with lock: clients.append(c)
        threading.Thread(target=reader, args=(c,), daemon=True).start()
threading.Thread(target=accept, daemon=True).start()
def send(msg):
    with lock: cs = list(clients)
    for c in cs:
        try: c.sendall((json.dumps(msg) + "\n").encode())
        except OSError: pass
ANSWER = "It is about 22 degrees and sunny in Karachi right now, so no jacket needed. Want the forecast for tomorrow?"
t0 = time.time(); last_sent = None
while True:
    try: want = json.load(open(ctl))
    except (OSError, ValueError): want = {"state": "auto"}
    t = time.time() - t0
    if want["state"] == "auto":
        ph = t % 14
        st = "idle" if ph < 2 else "listening" if ph < 7 else "thinking" if ph < 10 else "answer"
    else:
        st = want["state"]
    if st == "listening":
        lv = max(0, min(1, 0.45 + 0.4 * math.sin(t * 7) * math.sin(t * 2.3) + 0.15 * math.sin(t * 19)))
        send({"state": "listening", "level": round(lv, 3)})
    elif st == "thinking":
        if last_sent != "thinking": send({"state": "thinking", "text": "what is the weather like in Karachi"})
    elif st == "answer":
        if last_sent != "answer": send({"state": "answer", "text": ANSWER, "question": "what is the weather like in Karachi", "hold": 6, "speaking": True})
    elif last_sent != st:
        send({"state": st})
    last_sent = st
    with lock: ms = list(meters)
    for c in ms:
        try: c.sendall((json.dumps({"state": "idle", "meter": True, "level": round(0.5 + 0.4 * math.sin(t * 5), 3), "score": round(0.5 + 0.4 * math.sin(t), 3), "floor": 1830}) + "\n").encode())
        except OSError: pass
    time.sleep(0.08)
