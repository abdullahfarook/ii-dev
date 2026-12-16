#!/usr/bin/env python3
"""voice-ask.py WAV: speech to text (faster-whisper) -> claude -> notification (+ spoken answer).
Runs once per question and exits, so nothing stays in memory between questions. Prints '@state {json}' lines that the
daemon forwards to the bar pill. Settings come from va_config (ii Settings -> Voice)."""
import json, os, subprocess, sys, tempfile
import va_config, va_chat

HERE = os.path.dirname(os.path.abspath(__file__))
CFG = va_config.load()
WIDGET = os.environ.get("VOICE_WIDGET") == "1"     # the bar pill is showing progress: skip transient notifications
VOICE = os.environ.get("VOICE_PIPER_VOICE", os.path.join(HERE, "voices", "en_US-lessac-medium.onnx"))


def state(**kw):
    print("@state " + json.dumps(kw), flush=True)


def notify(title, body="", timeout=8000, always=False):
    if WIDGET and not always:
        return
    subprocess.run(["notify-send", "-a", "Voice assistant", "-t", str(timeout),
                    "-h", "string:x-canonical-private-synchronous:voice-assistant", title, body], check=False)


def transcribe(wav):
    from faster_whisper import WhisperModel
    m = WhisperModel(CFG["whisperModel"], device="cpu", compute_type="int8", cpu_threads=4,
                     download_root=os.path.join(HERE, "models", "whisper"))
    import wave
    import numpy as np
    with wave.open(wav) as w:   # read the WAV ourselves: faster-whisper's own decoder needs PyAV, which we skip
        audio = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float32) / 32768.0
    # condition_on_previous_text off + no-speech check: stops Whisper inventing sentences out of near-silence
    segs, _ = m.transcribe(audio, language="en", beam_size=1, vad_filter=False,
                           condition_on_previous_text=False, no_speech_threshold=0.5, log_prob_threshold=-0.8)
    return " ".join(s.text.strip() for s in segs).strip()


def speak(text):
    if not os.path.exists(VOICE):
        return
    out = tempfile.mktemp(suffix=".wav", prefix="voice-say-")
    try:
        piper = os.path.join(os.path.dirname(sys.executable), "piper")
        subprocess.run([piper, "--model", VOICE, "--output_file", out], input=text, text=True,
                       check=True, capture_output=True)
        subprocess.run(["pw-play", "--volume", str(CFG["volume"] / 100.0), out], check=False)
    except Exception as e:
        print("speak failed:", e, file=sys.stderr)
    finally:
        if os.path.exists(out): os.unlink(out)


def main():
    wav = sys.argv[1]
    try:
        state(state="thinking", text="")
        notify("Thinking…", timeout=60000)
        text = transcribe(wav)
        if not text:
            state(state="idle"); notify("Voice assistant", "I could not make out any words", always=True); return
        state(state="thinking", text=text)
        notify("You said", text, 60000)
        va_chat.add("user", text)                       # the quick-chat widget shows it
        answer = va_chat.answer(text, spoken=True, cfg=CFG)
        va_chat.add("assistant", answer)
        print(f"voice-ask: heard {text!r} -> {answer!r}", file=sys.stderr, flush=True)
        state(state="answer", text=answer, question=text, hold=CFG["answerSeconds"], speaking=CFG["speak"])
        if CFG["notifyAnswer"] or not CFG["showWidget"]:
            notify(text, answer, 20000, always=True)
        if CFG["speak"]:
            speak(answer)
            state(state="answer", text=answer, question=text, hold=CFG["answerSeconds"], speaking=False)
    except Exception as e:
        state(state="idle")
        notify("Voice assistant failed", str(e)[:300], always=True)
        raise
    finally:
        if os.path.exists(wav): os.unlink(wav)


if __name__ == "__main__":
    main()
