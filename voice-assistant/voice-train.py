#!/usr/bin/env python3
"""Train your own wake phrase from your voice (ii Settings -> Voice -> Your own wake word).

  voice-train.py train --name hello_ai --phrase "Hello AI" [--takes 6] [--source NODE]
  voice-train.py list                 JSON list of trained phrases
  voice-train.py delete NAME

How it works, in short: you say the phrase a few times and talk normally for a while (the microphone's own sound is the
point: the real mic and room are what it must work with). Then hundreds of synthetic voices (Piper, 904 speakers) say
the phrase and lots of other things, mixed with your room noise. openWakeWord's speech-embedding model turns every clip
into numbers, and a small logistic regression learns "phrase / not phrase" from them. The result is a tiny .npz file that
the daemon runs on the same embeddings (Custom detector in voice-assistant.py).
Progress goes to stdout as JSON lines for the Settings page: {"step": ..., ...}."""
import argparse, glob, json, os, random, re, subprocess, sys, time, urllib.request, wave
import numpy as np
import va_config

RATE, CHUNK = 16000, 1280
CLIP = 3 * RATE                 # every training clip is 3 s
HF = "https://huggingface.co/rhasspy/piper-voices/resolve/main/en/en_US/libritts_r/medium/"
VOICE = os.path.join(va_config.DATA, "voices", "en_US-libritts_r-medium.onnx")
CUSTOM = va_config.CUSTOM

SENTENCES = """what time is it|turn off the lights|play some music|how is the weather today|open the browser|set a timer for ten minutes
remind me to call mom|what is the capital of france|tell me a joke|good morning everyone|I need to finish this report
can you hear me|the quick brown fox jumps over the lazy dog|please send the email|where did I put my keys
how do I cook rice|let us have lunch together|that was a great movie|I will be there in five minutes
what is two plus two|read my messages|stop the music|I think it is going to rain|call the office
the meeting starts at noon|can you help me with this|volume up|what is on my calendar|good night
do you want some coffee|this code does not compile|restart the server|open the settings|I am running late
how far is the airport|translate this sentence|the weather is nice today|take a screenshot|thank you very much
see you tomorrow|that is an interesting idea|let me think about it|have you seen my phone|add milk to the list
what happened yesterday|check the build status|I just replaced my old laptop|play the next song|what is the news
who won the game|wake me up at seven|lock the screen|it is quite cold outside|I need a new keyboard
show me the logs|how many files are there|that sounds good to me|can we talk later|nice to meet you
the package arrived|let us try again|what does that mean|open the terminal|where is the nearest pharmacy""".replace("\n", "|").split("|")


def out(**kw):
    print(json.dumps(kw), flush=True)


def fail(msg):
    out(step="error", msg=msg)
    sys.exit(1)


# ------------------------------------------------------------------------------------------------------- microphone
class Mic:
    def __init__(self, source):
        cmd = ["pw-record", "--rate", str(RATE), "--channels", "1", "--format", "s16", "--latency", "80ms"]
        if source:
            cmd += ["--target", source]
        self.p = subprocess.Popen(cmd + ["-"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)

    def chunk(self):
        b = self.p.stdout.read(CHUNK * 2)
        if len(b) < CHUNK * 2:
            fail("the microphone stopped")
        x = np.frombuffer(b, dtype=np.int16).astype(np.float32)
        return (x - x.mean()).clip(-32768, 32767).astype(np.int16)

    def close(self):
        self.p.terminate()


def rms(x):
    return float(np.sqrt(np.mean(x.astype(np.float32) ** 2)))


def level(r, floor):
    return round(float(min(1.0, max(0.0, (r - floor) / max(floor * 2.5, 1200.0))) ** 0.7), 3)


def record(mic, seconds, step, floor, **info):
    """Record for `seconds`, sending the level to the UI as it goes. Returns (samples, per-chunk rms)."""
    n = int(seconds * RATE / CHUNK)
    chunks, rs = [], []
    for _ in range(n):
        c = mic.chunk()
        chunks.append(c); rs.append(rms(c))
        out(step=step, level=level(rs[-1], floor), **info)
    return np.concatenate(chunks), np.array(rs)


# ------------------------------------------------------------------------------------------------------ synthesis
def ensure_voice():
    for f in (VOICE, VOICE + ".json"):
        if not os.path.exists(f) or os.path.getsize(f) == 0:
            out(step="download", msg="Downloading the training voices (80 MB, once)…")
            os.makedirs(os.path.dirname(f), exist_ok=True)
            urllib.request.urlretrieve(HF + os.path.basename(f), f + ".part")
            os.replace(f + ".part", f)


class Synth:
    def __init__(self):
        from piper import PiperVoice
        self.v = PiperVoice.load(VOICE)
        self.rate = self.v.config.sample_rate
        self.n_speakers = self.v.config.num_speakers

    def say(self, text, rng, speaker=None):
        from piper.voice import SynthesisConfig
        cfg = SynthesisConfig(speaker_id=speaker if speaker is not None else rng.randrange(self.n_speakers),
                              length_scale=rng.uniform(0.75, 1.35), noise_scale=rng.uniform(0.4, 0.9),
                              noise_w_scale=rng.uniform(0.4, 0.9))
        a = np.concatenate([c.audio_int16_array for c in self.v.synthesize(text, cfg)]).astype(np.float32)
        a = np.interp(np.arange(0, len(a), self.rate / RATE), np.arange(len(a)), a)      # to 16 kHz
        return trim(a)


def trim(a, thr=0.02):
    """Cut the silence around speech (float array)."""
    m = np.abs(a) > thr * max(1.0, np.abs(a).max())
    if not m.any():
        return a
    i = np.flatnonzero(m)
    pad = int(0.08 * RATE)
    return a[max(0, i[0] - pad): i[-1] + pad]


def speed(a, f):
    return np.interp(np.arange(0, len(a), f), np.arange(len(a)), a)


def make_clip(speech, noise, rng, end_at=None):
    """3 s clip: room noise, speech ending `end_at` seconds in. Returns (clip int16, start, end) in samples (start/end
    None without speech). A "yes" window needs 16 embeddings (the first one ends ~2 s in), so phrases must end late."""
    bg = np.zeros(CLIP, np.float32)
    if noise is not None and len(noise) > CLIP:
        o = rng.randrange(len(noise) - CLIP)
        bg = noise[o:o + CLIP].astype(np.float32) * rng.uniform(0.3, 1.6)
    bg += np.random.default_rng(rng.randrange(1 << 30)).normal(0, rng.uniform(0, 60), CLIP)
    if speech is None:
        return bg.clip(-32768, 32767).astype(np.int16), None, None
    speech = speech[: int(2.3 * RATE)]
    s = max(0, int((end_at if end_at is not None else rng.uniform(1.3, 2.9)) * RATE) - len(speech))
    s = min(s, CLIP - len(speech))
    bg[s:s + len(speech)] += speech
    return bg.clip(-32768, 32767).astype(np.int16), s, s + len(speech)


def loud(a, rng, lo=0.08, hi=0.6):
    """Random loudness for a synthetic clip (float, full scale 32768)."""
    return a / max(1.0, np.abs(a).max()) * 32768 * rng.uniform(lo, hi)


def embeddings(feats, clips):
    return feats.embed_clips(np.stack(clips), batch_size=60, ncpu=4)


# ---------------------------------------------------------------------------------------------------- train
def window_labels(n_frames, start, end):
    """Label of each 16-embedding window of a clip: 1 = the phrase just ended, 0 = not, -1 = skip (ambiguous)."""
    labs = []
    for j in range(15, n_frames):
        t = 1280 * j + 12480                       # sample where the newest embedding of the window ends
        if start is None:
            labs.append(0)
        elif end - 1280 <= t <= end + 3 * 1280:
            labs.append(1)
        elif end - 3 * 1280 <= t < end - 1280 or end + 3 * 1280 < t <= end + 6 * 1280:
            labs.append(-1)
        else:
            labs.append(0)
    return labs


def cmd_train(a):
    phrase, name = a.phrase.strip(), re.sub(r"[^a-z0-9_]+", "_", a.name.lower()).strip("_")
    if not phrase or not name:
        fail("give the phrase a name")
    rng = random.Random(7)
    ensure_voice()
    out(step="start", msg="Getting ready…")
    mic = Mic(a.source)
    try:
        for _ in range(8): mic.chunk()                        # let the stream settle
        # 1. the room's own sound
        out(step="quiet", msg="Stay quiet for a moment…")
        noise, rs = record(mic, 4, "quiet", 1500.0)
        floor = float(np.median(rs))
        # 2. your phrase
        takes = []
        for i in range(1, a.takes + 1):
            for attempt in range(4):
                out(step="take", i=i, n=a.takes, msg=f"Say “{phrase}”", level=0.0)
                time.sleep(0.5)
                x, rs = record(mic, 2.8, "take", floor, i=i, n=a.takes)
                talking = rs > max(400.0, floor * 2.2)
                if talking.sum() >= 3:
                    idx = np.flatnonzero(talking)
                    seg = x[max(0, idx[0] * CHUNK - 3000): (idx[-1] + 1) * CHUNK + 3000]
                    takes.append(seg.astype(np.float32)); break
                out(step="retry", msg="I did not hear you, try again")
            else:
                fail("I could not hear you. Check the microphone in Settings.")
            out(step="took", i=i, n=a.takes)
        # 3. you, talking normally
        out(step="talk", msg="Now talk about anything for 15 seconds (not your phrase)", level=0.0)
        talk, _ = record(mic, 15, "talk", floor)
    finally:
        mic.close()

    X, Y, W, G = build(phrase, takes, talk, noise, rng)
    clf_params, metrics = fit_and_save(name, phrase, X, Y, W, G, rng, len(takes))
    out(step="done", name=name, phrase=phrase, recall=metrics["recall"], falseAlarm=metrics["falseAlarm"])


def build(phrase, takes, talk, noise, rng, progress=True, n_pos=500, n_neg=1800):
    """Training windows from: your real takes and talking (heavily varied), plus synthetic voices saying the phrase and
    everything else. Returns X (windows of 16 embeddings, flattened), Y (1 = phrase just ended), W (weights), G (clip ids)."""
    from openwakeword.utils import AudioFeatures
    synth = Synth()
    words = []
    if os.path.exists("/usr/share/dict/cracklib-small"):
        words = [w for w in open("/usr/share/dict/cracklib-small").read().split() if w.isalpha() and w.islower() and 3 <= len(w) <= 9]
    pw = phrase.lower().split()
    clips, meta = [], []            # clip, (start, end, weight, group)

    def add(speech, weight, group, positive=False, noise_arr=noise):
        c, s, e = make_clip(speech, noise_arr, rng, rng.uniform(2.0, 2.8) if positive else None)
        clips.append(c); meta.append((s, e, weight, group, positive))

    total = n_pos + n_neg
    for i in range(n_pos):                                     # synthetic voices saying the phrase
        add(loud(synth.say(phrase, rng), rng), 1.0, ("syn_pos", i), True)
        if progress and i % 25 == 0: out(step="synth", i=i, n=total, msg="Making voices…")
    for i, t in enumerate(takes):                              # your real takes, lots of variations
        for k in range(20):
            add(speed(t, rng.uniform(0.9, 1.1)) * rng.uniform(0.5, 1.6), 3.0, ("real_pos", i), True)
    pool = words or SENTENCES
    for i in range(n_neg):                                     # everything else, said by synthetic voices
        r = i % 8
        if r == 0: text = rng.choice(SENTENCES)
        elif r == 1: text = " ".join(rng.choice(pool) for _ in range(rng.randint(1, 4)))
        elif r == 2: text = rng.choice(pw)                                              # one word of the phrase
        elif r == 3: text = " ".join(rng.sample(pw, len(pw))[::-1])                      # the phrase reversed
        elif r in (4, 5, 6): text = pw[0] + " " + " ".join(rng.choice(pool) for _ in range(rng.randint(1, 2)))   # starts alike
        else: text = " ".join(rng.choice(pool) for _ in range(rng.randint(1, 2))) + " " + pw[-1]                 # ends alike
        add(loud(synth.say(text, rng), rng), 1.0, ("syn_neg", i))
        if progress and i % 100 == 0: out(step="synth", i=n_pos + i, n=total, msg="Making voices…")
    for i in range(60):                                        # you talking, in 3 s pieces
        o = rng.randrange(len(talk) - CLIP)
        c = (talk[o:o + CLIP].astype(np.float32) * rng.uniform(0.6, 1.5)).clip(-32768, 32767).astype(np.int16)
        clips.append(c); meta.append((None, None, 4.0, ("real_neg", i), False))
    for i in range(40):                                        # the room alone
        add(None, 1.0, ("noise", i))

    if progress: out(step="embed", msg="Learning the sound of it…")
    feats = AudioFeatures(ncpu=4)
    X, Y, W, G = [], [], [], []
    for lo in range(0, len(clips), 120):
        E = embeddings(feats, clips[lo:lo + 120])
        for ci, e in enumerate(E):
            s, en, wt, grp, positive = meta[lo + ci]
            labels = window_labels(e.shape[0], s if positive else None, en)   # only the phrase itself ends in a "yes"
            for lab, win in zip(labels, range(15, e.shape[0])):
                if lab < 0: continue
                if lab == 0 and s is None and rng.random() < 0.5: continue   # plenty of "nothing" windows
                X.append(e[win - 15: win + 1].reshape(-1)); Y.append(lab); W.append(wt); G.append(grp)
    return np.array(X, np.float32), np.array(Y), np.array(W, np.float32), G


MIN_THRESHOLD = 0.75   # custom phrases must score at least this, whatever the Settings slider says (few-shot models are twitchy)


def fit_and_save(name, phrase, X, Y, W, G, rng, ntakes):
    """Fit a small neural net (one hidden layer) on the windows. Measures it on a tenth of the synthetic clips held out
    (recall of the phrase, false-wake rate per 3 s clip at the threshold), then refits on everything and saves."""
    out(step="fit", msg="Training…")
    from sklearn.neural_network import MLPClassifier
    groups = sorted({g for g in G if g[0] in ("syn_pos", "syn_neg")})
    held = set(rng.sample(groups, len(groups) // 10))
    is_held = np.array([g in held for g in G])
    mu, sd = X.mean(0), X.std(0) + 1e-3
    Z = (X - mu) / sd
    reps = np.maximum(1, np.round(W)).astype(int)            # your own recordings count several times
    def fit(mask):
        idx = np.repeat(np.flatnonzero(mask), reps[mask])
        return MLPClassifier((96,), alpha=1.0, max_iter=60, batch_size=256, n_iter_no_change=4, tol=1e-3,
                             random_state=0, early_stopping=True).fit(Z[idx], Y[idx])
    clf = fit(~is_held)
    p = clf.predict_proba(Z[is_held])[:, 1]
    yh, gh = Y[is_held], [g for g, h in zip(G, is_held) if h]
    pos_g = sorted({g for g, y in zip(gh, yh) if y == 1})
    neg_g = sorted({g for g in gh if g not in pos_g})
    best = {}
    for g, pp, y in zip(gh, p, yh):
        best[(g, y)] = max(best.get((g, y), 0.0), pp)
    recall = float(np.mean([best[(g, 1)] > MIN_THRESHOLD for g in pos_g])) if pos_g else 0.0
    alarm = float(np.mean([max(best.get((g, 0), 0.0), best.get((g, 1), 0.0)) > MIN_THRESHOLD for g in neg_g])) if neg_g else 0.0
    clf = fit(np.ones(len(Y), bool))                         # final model: everything
    os.makedirs(CUSTOM, exist_ok=True)
    (w1, w2), (b1, b2) = clf.coefs_, clf.intercepts_
    np.savez(os.path.join(CUSTOM, name + ".npz"), mu=mu, sd=sd, w1=w1.astype(np.float32), b1=b1.astype(np.float32),
             w2=w2[:, 0].astype(np.float32), b2=float(b2[0]), min_threshold=MIN_THRESHOLD)
    metrics = {"name": name, "phrase": phrase, "created": time.strftime("%Y-%m-%d %H:%M"), "recall": round(recall, 2),
               "falseAlarm": round(alarm, 2), "takes": ntakes}
    with open(os.path.join(CUSTOM, name + ".json"), "w") as f:
        json.dump(metrics, f)
    return clf, metrics


def cmd_list(_):
    res = []
    for f in sorted(glob.glob(os.path.join(CUSTOM, "*.json"))):
        try: res.append(json.load(open(f)))
        except (OSError, ValueError): pass
    print(json.dumps(res))


def cmd_delete(a):
    for ext in (".npz", ".json"):
        try: os.unlink(os.path.join(CUSTOM, os.path.basename(a.name) + ext))
        except FileNotFoundError: pass
    print(json.dumps({"deleted": a.name}))


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    t = sub.add_parser("train"); t.add_argument("--name", required=True); t.add_argument("--phrase", required=True)
    t.add_argument("--takes", type=int, default=6); t.add_argument("--source", default="")
    t.set_defaults(f=cmd_train)
    sub.add_parser("list").set_defaults(f=cmd_list)
    d = sub.add_parser("delete"); d.add_argument("name"); d.set_defaults(f=cmd_delete)
    a = ap.parse_args(); a.f(a)
