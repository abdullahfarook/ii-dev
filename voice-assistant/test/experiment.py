#!/usr/bin/env python3
"""Tuning bench for voice-train.py's classifier: fabricates the user's takes/talking (speaker 777), builds the training
set once, then compares classifier settings on held-out speakers and other phrases. Offline, no mic.
  venv/bin/python test/experiment.py"""
import importlib.util, os, pickle, random, sys, time
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE); sys.path.insert(0, ROOT)
spec = importlib.util.spec_from_file_location("vt", ROOT + "/voice-train.py"); vt = importlib.util.module_from_spec(spec); spec.loader.exec_module(vt)
from openwakeword.utils import AudioFeatures
PHRASE = os.environ.get("PHRASE", "hello AI")
S = vt.Synth(); rng = random.Random(3); nrng = np.random.default_rng(3)
noise = (nrng.normal(0, 1500, 16000 * 4)).astype(np.int16)
def say(text, sp, level=0.35): return vt.loud(S.say(text, random.Random(sp), sp), rng, level, level)
CACHE = "/tmp/claude-1000/s/575711263189/scratchpad/exp-data.pkl"
if os.path.exists(CACHE) and not os.environ.get("REBUILD"):
    X, Y, W, G = pickle.load(open(CACHE, "rb"))
else:
    takes = [say(PHRASE, 777, rng.uniform(0.2, 0.5)) for _ in range(5)]
    talk = np.concatenate([say(t, 777, 0.3) for t in vt.SENTENCES[:20]]).astype(np.int16)
    t0 = time.time(); X, Y, W, G = vt.build(PHRASE, takes, talk, noise, rng, progress=False)
    print(f"built {len(X)} windows ({int(Y.sum())} positive) in {time.time()-t0:.0f}s"); pickle.dump((X, Y, W, G), open(CACHE, "wb"))

feats = AudioFeatures()
def windows(speech):
    c, s, e = vt.make_clip(speech, noise, random.Random(1), end_at=2.4)
    E = feats.embed_clips(c[None])[0]
    return np.stack([E[j - 15:j + 1].reshape(-1) for j in range(15, len(E))])
POS = [windows(say(PHRASE, sp, 0.4)) for sp in (5, 120, 333, 640, 801, 50, 222, 444)]
negs = ["hey jarvis", "hello", "okay computer", "what time is it", "play some music please", "hello there my friend",
        "hello Alex", "AI", "hi there", "turn on the light", "high five", "hello world"]
NEG = [windows(say(t, sp, 0.4)) for t in negs for sp in (777, 5, 120, 333)]
mu, sd = X.mean(0), X.std(0) + 1e-3
from sklearn.linear_model import LogisticRegression
from sklearn.neural_network import MLPClassifier
def evaluate(name, predict):
    pr = [predict((w - mu) / sd).max() for w in POS]; ng = [predict((w - mu) / sd).max() for w in NEG]
    print(f"{name:34s} recall@.5 {np.mean([p > .5 for p in pr]):.2f}  false@.5 {np.mean([n > .5 for n in ng]):.2f}   "
          f"false@.9 {np.mean([n > .9 for n in ng]):.2f} recall@.9 {np.mean([p > .9 for p in pr]):.2f}   median pos {np.median(pr):.2f} max neg {max(ng):.2f}")
Z = (X - mu) / sd
reps = np.maximum(1, np.round(W)).astype(int)
kind = np.array([g[0] for g in G])
def mlp(h, max_iter, bs, keep_neg):
    r = np.random.default_rng(0)
    keep = ~((kind == "syn_neg") & (r.random(len(Y)) > keep_neg))
    idx = np.repeat(np.flatnonzero(keep), reps[keep])
    t = time.time()
    clf = MLPClassifier((h,), alpha=1.0, max_iter=max_iter, batch_size=bs, n_iter_no_change=4, tol=1e-3, random_state=0, early_stopping=True).fit(Z[idx], Y[idx])
    return clf, time.time() - t
for h, mi, bs, kn in ((96, 60, 256, 1.0), (64, 60, 256, 1.0), (32, 60, 256, 1.0)):
    clf, dt = mlp(h, mi, bs, kn)
    evaluate(f"MLP h={h} it={mi} bs={bs} keepneg={kn} [{dt:.0f}s, {clf.n_iter_} it]", lambda z: clf.predict_proba(z)[:, 1])
