pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

/**
 * Live state of the voice assistant daemon (~/.local/share/voice-assistant, see ii-dev/voice-assistant).
 * It listens on a Unix socket and sends one JSON line per change: {"state": "idle|listening|thinking|answer|off", ...}.
 * The bar pill (VoicePill.qml) and the Settings page (VoiceAssistantConfig.qml) read this.
 * Only connects while the pill is enabled or the Settings page is open; retries every 3 s.
 */
Singleton {
    id: root

    // ---- what the daemon says
    property string state: "idle"        // off | idle | listening | thinking | answer
    property real level: 0               // 0..1, mic loudness above the room's noise (while listening)
    property string text: ""             // what you said (thinking) or the answer (answer)
    property string question: ""
    property bool speaking: false
    property real answerHold: 8          // seconds the answer stays in the bar
    // microphone test (Settings): the daemon sends these only while meterWanted is true
    property real meterLevel: 0
    property real meterScore: 0
    property real meterFloor: 0

    // ---- what the UI asks for
    property bool meterWanted: false     // Settings: microphone test
    property bool pageOpen: false        // Settings page is open: stay connected to show the status
    property bool pauseWanted: false     // Settings: training records your phrase, so the daemon must not wake on it
    readonly property bool pillEnabled: Config.options?.voiceAssistant?.showWidget ?? true
    readonly property bool connected: socket.connected
    // the pill shows while listening / thinking, and for `answerHold` seconds after an answer
    property bool answerVisible: false
    // quick AI chat (QuickChat.qml): open by shortcut, or by itself when you ask by voice
    property bool chatOpen: false
    readonly property bool chatOnVoice: Config.options?.voiceAssistant?.chatOnVoice ?? true
    readonly property bool pillShown: pillEnabled && connected && (state === "listening" || state === "thinking" || answerVisible)
    readonly property string socketPath: (Quickshell.env("VOICE_SOCKET") || `${Quickshell.env("XDG_RUNTIME_DIR")}/voice-assistant.sock`)

    function dismiss() {  // click on the pill
        answerVisible = false;
    }

    function handle(line) {
        let m;
        try { m = JSON.parse(line); } catch (e) { return; }
        if (m.meter) {
            meterLevel = m.level ?? 0;
            meterScore = m.score ?? 0;
            meterFloor = m.floor ?? 0;
            return;
        }
        const s = m.state ?? "idle";
        if (s === "listening") answerVisible = false;
        if (chatOnVoice && ((s === "thinking" && m.text) || s === "answer")) chatOpen = true;
        if (s === "answer") {
            if (state !== "answer" || m.text !== text) {   // a new answer: show it for `hold` seconds
                answerHold = m.hold ?? 8;
                answerVisible = true;
                holdTimer.restart();
            }
            question = m.question ?? "";
            speaking = m.speaking ?? false;
        }
        if (s === "off" || s === "idle") speaking = false;
        text = m.text ?? (s === "thinking" ? "" : text);
        level = m.level ?? 0;
        state = s;
    }

    Timer {
        id: holdTimer
        interval: root.answerHold * 1000
        onTriggered: root.answerVisible = false
    }

    function sendMeter() {
        if (socket.connected)
            socket.write(JSON.stringify({ cmd: "meter", on: root.meterWanted }) + "\n");
    }
    onMeterWantedChanged: sendMeter()
    function sendPause() {
        if (socket.connected)
            socket.write(JSON.stringify({ cmd: "pause", on: root.pauseWanted }) + "\n");
    }
    onPauseWantedChanged: sendPause()

    Socket {
        id: socket
        path: root.socketPath
        onConnectedChanged: {
            if (connected) { root.sendMeter(); root.sendPause(); }
            else { root.state = "idle"; root.level = 0; }
        }
        parser: SplitParser {
            onRead: data => root.handle(data)
        }
    }

    // connect only while something needs it; the daemon may start after the shell, so try again until it answers
    readonly property bool wantConnection: pillEnabled || meterWanted || pageOpen || pauseWanted
    onWantConnectionChanged: socket.connected = wantConnection
    Component.onCompleted: socket.connected = wantConnection
    Timer {
        interval: 3000
        repeat: true
        running: root.wantConnection && !socket.connected
        onTriggered: { socket.connected = false; socket.connected = true; }
    }
}
