#!/usr/bin/env python3
"""socket-client.py SOCKET SECONDS: connects like the bar pill does and prints the state sequence it sees."""
import json, socket, sys, time
for _ in range(100):
    try:
        s = socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); break
    except OSError: time.sleep(0.2)
s.settimeout(0.5); buf = b""; seq = []; t0 = time.time(); levels = []
while time.time() - t0 < float(sys.argv[2]):
    try: buf += s.recv(4096)
    except socket.timeout: continue
    while b"\n" in buf:
        line, buf = buf.split(b"\n", 1); m = json.loads(line)
        if m["state"] == "listening": levels.append(m.get("level", 0))
        if not seq or seq[-1][0] != m["state"]: seq.append((m["state"], m.get("text", "")[:60]))
print("states seen:", " -> ".join(f"{a}" + (f" ({b!r})" if b else "") for a, b in seq))
if levels: print(f"listening levels: {len(levels)} messages, min {min(levels):.2f} max {max(levels):.2f}")
