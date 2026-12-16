#!/usr/bin/env python3
"""Always-on wake word listener. Cheap by design:
- audio comes from `pw-record` (16 kHz mono) as a plain byte stream;
- a volume gate keeps the wake model idle while the room is quiet;
- after the wake word it records until you stop talking, then hands the WAV to voice-ask.py (own process, so the
  speech model's memory is freed after every question);
- it serves its state ("listening", "thinking", "answer" + live mic level) as JSON lines on a Unix socket: the bar pill
  and the Settings page in ii connect to it.
Settings: ii Settings -> Voice (the `voiceAssistant` object of config.json), applied live. See va_config.py."""
import collections, json, os, select, socket, subprocess, sys, tempfile, threading, time, wave
import numpy as np
import va_config

HERE = os.path.dirname(os.path.abspath(__file__))
RATE, CHUNK = 16000, 1280                      # 80 ms frames: what openWakeWord expects
SOCK = os.environ.get("VOICE_SOCKET") or os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "voice-assistant.sock")
SPEECH_RMS, SPEECH_RATIO, GATE_RATIO, MIN_RMS = 400.0, 2.2, 1.6, 150.0
GRACE = 0.8            # seconds after the wake word before we judge whether the question started
MAX_SECONDS, NO_SPEECH_SECONDS = 15.0, 5.0
DEBUG = os.environ.get("VOICE_DEBUG") == "1"


def log(*a):
    print(*a, file=sys.stderr, flush=True)


# ---------------------------------------------------------------------------------------------------- state server
class Hub:
    """Unix socket that broadcasts one JSON object per line. Clients may send {"cmd":"meter","on":true} to get the live
    mic level even while idle (Settings' microphone test)."""

    def __init__(self, path):
        self.path, self.clients, self.meters, self.pausers, self.lock = path, [], set(), set(), threading.Lock()
        self.last = {"state": "idle"}

    def start(self):
        try: os.unlink(self.path)
        except FileNotFoundError: pass
        srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        srv.bind(self.path); os.chmod(self.path, 0o600); srv.listen(8)
        threading.Thread(target=self._accept, args=(srv,), daemon=True).start()

    def _accept(self, srv):
        while True:
            c, _ = srv.accept()
            with self.lock:
                self.clients.append(c)
            self._send(c, self.last)
            threading.Thread(target=self._read, args=(c,), daemon=True).start()

    def _read(self, c):
        try:
            with c.makefile("r") as f:
                for line in f:
                    try: m = json.loads(line)
                    except ValueError: continue
                    with self.lock:
                        if m.get("cmd") == "meter":
                            (self.meters.add if m.get("on") else self.meters.discard)(c)
                        elif m.get("cmd") == "pause":     # Settings is recording your phrase: don't wake on it
                            (self.pausers.add if m.get("on") else self.pausers.discard)(c)
        except OSError:
            pass
        self._drop(c)

    def _drop(self, c):
        with self.lock:
            if c in self.clients: self.clients.remove(c)
            self.meters.discard(c)
            self.pausers.discard(c)
        try: c.close()
        except OSError: pass

    def _send(self, c, msg):
        try:
            if not select.select([], [c], [], 0.3)[1]:      # a frozen client must never block the listener
                raise OSError("client not reading")
            c.sendall((json.dumps(msg) + "\n").encode())
        except (OSError, ValueError):
            self._drop(c)

    def send(self, msg, remember=True):
        if remember and "state" in msg and not msg.get("meter"):
            self.last = msg
        with self.lock:
            cs = list(self.clients)
        for c in cs:
            self._send(c, msg)

    @property
    def count(self):
        return len(self.clients)

    @property
    def wants_meter(self):
        return bool(self.meters)

    @property
    def paused(self):
        return bool(self.pausers)


hub = Hub(SOCK)


# --------------------------------------------------------------------------------------------------------- helpers
def open_mic(source):
    cmd = ["pw-record", "--rate", str(RATE), "--channels", "1", "--format", "s16", "--latency", "80ms"]
    if source:
        cmd += ["--target", source]
    return subprocess.Popen(cmd + ["-"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)


def read_chunk(mic):
    buf = mic.stdout.read(CHUNK * 2)
    if len(buf) < CHUNK * 2:
        raise EOFError("microphone stream ended")
    return np.frombuffer(buf, dtype=np.int16)


def clean(x):
    """Remove the constant offset some mics add, so volume checks and the model see the sound only."""
    f = x.astype(np.float32)
    return (f - f.mean()).clip(-32768, 32767).astype(np.int16)


def rms(x):
    return float(np.sqrt(np.mean(x.astype(np.float32) ** 2)))


def track_floor(floor, level, warmup):
    """The room's steady noise level: follows quiet down fast and loud up slowly, so speech doesn't raise it.
    In the first seconds it learns fast both ways."""
    return floor + (level - floor) * (0.2 if level < floor else 0.1 if warmup else 0.002)


def meter_level(level, floor):
    """0..1 for the animation: how far above the room's noise the sound is."""
    return float(min(1.0, max(0.0, (level - floor) / max(floor * 2.5, 1200.0))) ** 0.7)


def notify(title, body="", timeout=6000):
    subprocess.run(["notify-send", "-a", "Voice assistant", "-t", str(timeout),
                    "-h", "string:x-canonical-private-synchronous:voice-assistant", title, body], check=False)


def save_wav(samples):
    fd, path = tempfile.mkstemp(suffix=".wav", prefix="voice-ask-")
    os.close(fd)
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE); w.writeframes(samples.tobytes())
    return path


# -------------------------------------------------------------------------------------------------------- detectors
def model_path(name):
    """A bundled model name (hey_jarvis, alexa, hey_mycroft, timer, weather) or the path of your own .onnx."""
    if os.path.exists(name):
        return name
    import openwakeword
    return os.path.join(os.path.dirname(openwakeword.__file__), "resources", "models", f"{name}_v0.1.onnx")


class Bundled:
    """One of openWakeWord's ready-made words."""
    def __init__(self, name):
        from openwakeword.model import Model
        self.m = Model(wakeword_model_paths=[model_path(name)])

    min_threshold = 0.0
    fresh_on_open = False

    def score(self, c):
        return max(self.m.predict(c).values(), default=0.0)

    def reset(self):
        self.m.reset()


class Custom:
    """A phrase trained in Settings from your own voice (voice-train.py): a small neural net on openWakeWord's speech
    embeddings. It must score high on two frames in a row, which cuts the false wakes."""
    def __init__(self, path):
        d = np.load(path)
        self.mu, self.sd, self.w1, self.b1, self.w2, self.b2 = (d[k] for k in ("mu", "sd", "w1", "b1", "w2", "b2"))
        self.min_threshold = float(d["min_threshold"])
        self.reset()

    fresh_on_open = True    # restart the feature buffer each time the volume gate opens (see session())
    WARMUP = 17             # a fresh feature buffer starts as random noise: its first 16 frames are meaningless

    def score(self, c):
        self.f(c)
        self.n += 1
        if self.n < self.WARMUP:
            return 0.0
        z = (self.f.get_features(16).reshape(-1) - self.mu) / self.sd
        p = float(1.0 / (1.0 + np.exp(-(np.maximum(z @ self.w1 + self.b1, 0.0) @ self.w2 + self.b2))))
        s, self.prev = min(p, self.prev), p
        return s

    def reset(self):
        from openwakeword.utils import AudioFeatures
        self.f, self.prev, self.n = AudioFeatures(), 0.0, 0


def make_detector(word):
    if word.startswith("custom:"):
        p = va_config.custom_path(word[7:])
        if os.path.exists(p):
            return Custom(p)
        log(f"custom word {word!r} not found, using hey_jarvis")
        word = "hey_jarvis"
    return Bundled(word)


# ----------------------------------------------------------------------------------------------------------- session
def record_question(mic, floor, cfg):
    """Frames from now until the speaker stops (the mic level goes to the bar pill). None if nobody speaks."""
    talking = max(SPEECH_RMS, floor * SPEECH_RATIO)
    end_silence = cfg["endSilenceMs"] / 1000.0
    frames, quiet, spoke, t0 = [], 0.0, False, time.time()
    while time.time() - t0 < MAX_SECONDS:
        c = clean(read_chunk(mic))
        frames.append(c)
        lv = rms(c)
        hub.send({"state": "listening", "level": round(meter_level(lv, floor), 3)})
        if len(frames) * CHUNK / RATE < GRACE:   # the wake word's own tail doesn't count as the start of the question
            continue
        if lv > talking:
            spoke, quiet = True, 0.0
        else:
            quiet += CHUNK / RATE
        if spoke and quiet >= end_silence:
            break
        if not spoke and time.time() - t0 > NO_SPEECH_SECONDS:
            return None
    return np.concatenate(frames) if spoke else None


def run_ask(wav, cfg):
    """voice-ask.py prints '@state {json}' lines while it works: pass them on to the bar."""
    env = dict(os.environ, VOICE_WIDGET="1" if (cfg["showWidget"] and hub.count) else "0")
    p = subprocess.Popen([sys.executable, os.path.join(HERE, "voice-ask.py"), wav], stdout=subprocess.PIPE,
                         text=True, env=env)
    for line in p.stdout:
        if line.startswith("@state "):
            try: hub.send(json.loads(line[7:]))
            except ValueError: pass
        else:
            log(line.rstrip())
    p.wait()
    hub.send({"state": "idle"})


def session(cfg):
    """Listen with these settings until they change (returns) or the mic fails (raises EOFError)."""
    detector = make_detector(cfg["wakeWord"])
    threshold = max(cfg["threshold"] / 100.0, detector.min_threshold)
    log(f"voice-assistant: listening for {cfg['wakeWord']!r} (threshold {threshold:.2f}, mic {cfg['micSource'] or 'default'})")
    mic = open_mic(cfg["micSource"])
    try:
        floor, open_until, preroll, seen = None, 0.0, collections.deque(maxlen=30), 0
        gate_was_open, last_check = False, time.time()
        while True:
            c = clean(read_chunk(mic))
            level, now = rms(c), time.time()
            if now - last_check > 1.5:
                last_check = now
                if va_config.load() != cfg:
                    return
            floor = level if floor is None else floor
            if level > max(MIN_RMS, floor * GATE_RATIO):
                open_until = now + 2.0              # keep the model awake 2 s after the last sound
            seen += 1
            floor = track_floor(floor, level, seen < 50)
            metering = hub.wants_meter
            if now > open_until and not metering:
                gate_was_open = False
                preroll.append(c)
                continue
            if not gate_was_open:                    # replay the last 2.4 s so the first word isn't lost
                if detector.fresh_on_open:
                    detector.reset()
                for p in preroll:
                    detector.score(p)
                preroll.clear()
                gate_was_open = True
            score = detector.score(c)
            if metering:
                hub.send({"state": "idle", "meter": True, "level": round(meter_level(level, floor), 3),
                          "score": round(float(score), 3), "floor": round(floor)}, remember=False)
            if DEBUG and score > 0.05:
                log(f"score {score:.2f} level {level:.0f} floor {floor:.0f}")
            if score < threshold or hub.paused:
                continue
            log("wake word heard")
            widget = cfg["showWidget"] and hub.count > 0
            hub.send({"state": "listening", "level": 0.0})
            if not widget:
                notify("Listening…", "Say your question")
            speech = record_question(mic, floor, cfg)
            if speech is None:
                hub.send({"state": "idle"})
                if not widget:
                    notify("Voice assistant", "I heard nothing", 3000)
                detector.reset()
                continue
            wav = save_wav(speech)
            mic.terminate()                          # deaf while answering, so its own voice can't wake it
            run_ask(wav, cfg)
            return
    finally:
        mic.terminate()


def main():
    hub.start()
    while True:
        cfg = va_config.load()
        if not cfg["enabled"]:
            hub.send({"state": "off"})
            while not va_config.load()["enabled"]:
                time.sleep(1.5)
            hub.send({"state": "idle"})
            continue
        try:
            session(cfg)
        except EOFError as e:
            log("voice-assistant:", e); time.sleep(2)
        except Exception as e:                       # a bad model file etc: report, wait, retry
            log("voice-assistant: error:", repr(e)); time.sleep(5)


if __name__ == "__main__":
    main()
