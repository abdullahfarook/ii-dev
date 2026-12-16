#!/usr/bin/env python3
"""Shared chat history of the quick AI chat (bar widget) and the voice assistant.
  va_chat.py ask TEXT    add TEXT as your message, ask Claude with the earlier messages as context, add the answer
  va_chat.py clear       start a new session (forget the history)
History lives in ~/.local/state/voice-assistant/chat.json (VOICE_CHAT_FILE overrides): a list of {role, text, t}.
The bar chat watches that file, so typed and spoken questions both show up there."""
import json, os, subprocess, sys, tempfile, time
import va_config

PATH = os.environ.get("VOICE_CHAT_FILE") or os.path.expanduser("~/.local/state/voice-assistant/chat.json")
KEEP = 200            # messages kept on disk
CONTEXT = 24          # last messages sent to Claude
CHAT_PROMPT = ("You are a quick assistant in a desktop chat box. Answer directly and briefly. Plain text with light "
               "markdown (short lists, `code`) is fine; no long preambles.")
SPOKEN_PROMPT = ("You are a voice assistant. Your answer is read aloud: reply in one to three short plain sentences, "
                 "no markdown, no lists, no code blocks. If the question needs more than that, give the short version "
                 "and offer more.")


def load():
    try:
        with open(PATH) as f:
            data = json.load(f)
        return [m for m in data if isinstance(m, dict) and m.get("role") in ("user", "assistant")]
    except Exception:
        return []


def save(msgs):
    os.makedirs(os.path.dirname(PATH), exist_ok=True)
    tmp = PATH + ".tmp"
    with open(tmp, "w") as f:
        json.dump(msgs[-KEEP:], f, ensure_ascii=False)
    os.replace(tmp, PATH)          # atomic: the shell never reads half a file


def add(role, text):
    msgs = load()
    msgs.append({"role": role, "text": text, "t": int(time.time())})
    save(msgs)


def clear():
    save([])


def answer(text, spoken=False, cfg=None):
    """Ask Claude with the stored history as context (the new question must already be last in the history or not
    be in it: it is passed separately). Returns the answer text."""
    cfg = cfg or va_config.load()
    hist = load()
    if hist and hist[-1]["role"] == "user" and hist[-1]["text"] == text:
        hist = hist[:-1]
    lines = [("User: " if m["role"] == "user" else "Assistant: ") + m["text"] for m in hist[-CONTEXT:]]
    prompt = ("Conversation so far:\n" + "\n".join(lines) + "\n\n" if lines else "") + "User: " + text
    system = (SPOKEN_PROMPT if spoken else CHAT_PROMPT)
    if cfg["extraPrompt"].strip():
        system += "\n\n" + cfg["extraPrompt"].strip()
    env = {k: v for k, v in os.environ.items() if not (k.startswith("CLAUDE_CODE_") or k == "CLAUDECODE")}
    try:
        r = subprocess.run(["claude", "-p", "--model", cfg["claudeModel"], "--tools", "", "--no-session-persistence",
                            "--disable-slash-commands", "--append-system-prompt", system, prompt],
                           capture_output=True, text=True, timeout=120, env=env, cwd=tempfile.gettempdir())
        return r.stdout.strip() or ("Claude gave no answer: " + (r.stderr.strip()[:200] or "unknown error"))
    except Exception as e:
        return "Claude failed: " + str(e)[:200]


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "ask" and len(sys.argv) > 2:
        q = " ".join(sys.argv[2:]).strip()
        add("user", q)
        add("assistant", answer(q))
    elif cmd == "clear":
        clear()
    else:
        sys.exit(__doc__)
