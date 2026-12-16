"""Settings of the voice assistant: the `voiceAssistant` object of ii's config.json (edited in ii Settings -> Voice).
Test override: VOICE_CONFIG=/path/to/config.json."""
import json, os

PATH = os.environ.get("VOICE_CONFIG") or os.path.expanduser("~/.config/illogical-impulse/config.json")
DATA = os.path.expanduser("~/.local/share/voice-assistant")
CUSTOM = os.environ.get("VOICE_CUSTOM_DIR") or os.path.join(DATA, "custom")   # trained phrases (tests override)
BUNDLED_WORDS = ["hey_jarvis", "alexa", "hey_mycroft", "timer", "weather"]

DEFAULTS = {
    "enabled": True,
    "wakeWord": "hey_jarvis",    # a bundled word, or "custom:<name>" (trained in Settings -> Voice)
    "threshold": 50,             # percent: how sure it must be before waking (higher = stricter)
    "micSource": "",             # PipeWire node name; "" = the default mic
    "showWidget": True,          # animated pill in the bar while it listens and answers
    "chatOnVoice": True,         # open the quick chat when you ask by voice
    "notifyAnswer": True,        # answer as a notification too
    "speak": True,               # read the answer aloud
    "volume": 100,               # percent, of the spoken answer
    "claudeModel": "haiku",
    "whisperModel": "base.en",
    "endSilenceMs": 1000,        # quiet that ends your question
    "answerSeconds": 8,          # how long the answer stays in the bar
    "extraPrompt": "",           # added to the instructions Claude gets
}


def load():
    """Defaults overlaid with the file's values (wrong types are ignored). Never raises."""
    cfg = dict(DEFAULTS)
    try:
        with open(PATH) as f:
            mine = json.load(f).get("voiceAssistant", {})
        for k, d in DEFAULTS.items():
            v = mine.get(k, d)
            if isinstance(d, bool): ok = isinstance(v, bool)
            elif isinstance(d, int): ok = isinstance(v, (int, float)) and not isinstance(v, bool)
            else: ok = isinstance(v, str)
            if ok: cfg[k] = v
    except (OSError, ValueError, AttributeError):
        pass
    return cfg


def custom_path(name):
    return os.path.join(CUSTOM, name + ".npz")
