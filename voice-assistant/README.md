# Voice assistant

Say the wake word (**"hey jarvis"** by default, or your own phrase), then your question. A pill in the bar shows moving
lines while it listens, then the answer; the answer is also spoken and sent as a notification. Light on purpose: while the
room is quiet the wake-word model sleeps (about 1% of one core, ~200 MB RAM). Nothing leaves the laptop until the wake
word: then only the **text** of your question goes to `claude -p`, which runs with **no tools** (nothing you say can run
a command).

**Everything is configured in ii Settings -> Voice** (wake word, strictness, microphone + level test, your own wake
word, answers, models). Changes apply live, no restart.

```
pw-record (16 kHz mic) -> volume gate -> wake word model ("hey jarvis" | your own phrase)
   -> record until you stop talking -> voice-ask.py (own process, exits after each question)
        faster-whisper -> claude -p --tools "" -> notification + Piper voice
daemon <-- Unix socket $XDG_RUNTIME_DIR/voice-assistant.sock (JSON lines) --> bar pill + Settings page
```

## Files

| File | What |
|---|---|
| `voice-assistant.py` | the always-on daemon (systemd user service `voice-assistant`): listens, serves state on the socket |
| `voice-ask.py` | one question: speech to text, Claude, notification, speech. Prints `@state {json}` lines the daemon forwards |
| `voice-train.py` | trains your own wake phrase (called by Settings): `train`, `list`, `delete` |
| `va_config.py` | reads the `voiceAssistant` object of `~/.config/illogical-impulse/config.json` (defaults here and in `patch-ii.py`) |
| `qml/VoiceAssistant.qml` | service singleton: the socket client (state, level, mic test, pause) |
| `qml/VoicePill.qml` | the bar pill, drawn over the bar's media widget |
| `qml/VoiceAssistantConfig.qml` | the Settings page |
| `patch-ii.py` | installs those 3 files and patches `Config.qml` (settings), `settings.qml` (page), `Media.qml` (pill). Idempotent |
| `install.sh` | everything, no root. `--enable` starts it at login; `--uninstall` removes the service |
| `test/` | `run-cage.sh` (GUI test in headless cage with a mock daemon), `fake-mic-test.sh`, `train-test.py`, `experiment.py` |

## Settings (config.json -> `voiceAssistant`)

`enabled`, `wakeWord` (`hey_jarvis`, `alexa`, `hey_mycroft`, `timer`, `weather`, or `custom:<name>`), `threshold`
(strictness %), `micSource` (PipeWire node, `""` = default), `showWidget`, `notifyAnswer`, `speak`, `volume`,
`claudeModel`, `whisperModel`, `endSilenceMs`, `answerSeconds`, `extraPrompt`. The only env switch left is
`VOICE_DEBUG=1` in `~/.config/voice-assistant/env` (wake scores in the journal).

## Your own wake word ("Hello AI")

Settings -> Voice -> Your own wake word: type the phrase, say it 6 times, talk normally for 15 s. `voice-train.py`
then makes hundreds of synthetic voices (Piper `libritts_r`, 904 speakers) say the phrase and lots of other things,
mixes them with your room noise, embeds every clip with openWakeWord's speech-embedding model and fits a small neural
net (one hidden layer, `.npz` of weights in `~/.local/share/voice-assistant/custom/`). The daemon runs it on the same
embeddings (`Custom` detector) and needs 2 high scores in a row, at least 75%.

It is a few-shot model, so expect more false wakes than the bundled words, especially for near-misses ("hello Alex"
vs "hello AI"). Longer phrases (3+ syllables) are much better. The Settings page shows held-out test numbers.

While training, the page sends `pause` so the daemon doesn't wake on your phrase.

## Things learned

- **Mics here are loud.** Default source `Mic1` has a constant ~19000 rms hiss (full scale); `Mic2` ~1800. The gate and the
  "you are talking" level are **relative to the measured noise**, and the constant offset is removed first.
- The wake word fires while "jarvis" is still being said, so the first 0.8 s after it never counts as the start of the
  question; otherwise the recording ended at once and Whisper invented sentences from silence (also guarded by `no_speech_threshold`).
- faster-whisper's own file reader needs PyAV, which breaks here: the WAV is read with `wave` and passed as an array.
- The daemon closes the mic while it answers, so its own voice can't wake it.
- Training bugs worth remembering: (1) only the phrase clips may carry "yes" windows; labelling the end of *any* speech as
  "yes" makes the model fire on everything. (2) A window needs 16 embeddings, so the first can end ~2 s into a 3 s clip:
  place the phrase to end at 2.0-2.8 s or there are no "yes" windows. (3) The "user" in tests must be the same voice in the
  takes and the talking, or the model learns the speaker.
- `whisper-cpp` needs root; the auto-mode classifier denied `pkexec`, so speech to text is pip `faster-whisper`.
- The pill only shows where `Media` shows (bars wide enough to show the media title). Narrow bar: no pill, notifications
  of the answer only.

## Use

```sh
./install.sh --enable                      # first time (then restart the shell once)
systemctl --user stop voice-assistant      # off (or untick it in Settings -> Voice)
journalctl --user -u voice-assistant -f    # what it hears
test/run-cage.sh                           # GUI test (cage + mock daemon); `state listening|thinking|answer`, `shot FILE.png`
```

## Quick AI chat

Super+Ctrl+A (or `qs -c ii ipc call quickChat toggle`) turns the bar's media spot into a text box. Type, press Enter; the
conversation drops down below it, like the media controls. Questions you ask by voice show up in the same chat (and open it,
switch off in Settings -> Voice). History is kept in `~/.local/state/voice-assistant/chat.json` until you press the
"New chat" button in the box. Files: `qml/QuickChat.qml` (UI), `va_chat.py` (history + Claude call, shared with `voice-ask.py`).
Typed answers may be longer than spoken ones. Esc or a click outside closes it. `test/run-cage.sh` tests it with a fake `claude`.
