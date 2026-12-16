import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * ii Settings -> Voice: everything about the voice assistant (~/repos/ii-dev/voice-assistant).
 * Settings live in config.json under "voiceAssistant" and are applied live by the daemon.
 */
ContentPage {
    id: page
    forceWidth: true

    readonly property var cfg: Config.options.voiceAssistant
    readonly property string vaDir: Quickshell.env("VOICE_DIR") || `${Quickshell.env("HOME")}/.local/share/voice-assistant`
    property var mics: []        // [{name, description}] from PipeWire
    property var trained: []     // [{name, phrase, recall, falseAlarm, created}] your own wake words

    // ---- training state (driven by voice-train.py's JSON lines)
    property bool training: false
    property string trainPhrase: ""
    property string trainName: ""
    property string trainStep: ""
    property string trainMsg: ""
    property int trainI: 0
    property int trainN: 0
    property real trainLevel: 0
    property string trainResult: ""
    property var trainHistory: new Array(18).fill(0)

    readonly property var bundledWords: [
        { displayName: "Hey Jarvis", icon: "graphic_eq", value: "hey_jarvis" },
        { displayName: "Alexa", icon: "graphic_eq", value: "alexa" },
        { displayName: "Hey Mycroft", icon: "graphic_eq", value: "hey_mycroft" },
        { displayName: "Timer", icon: "graphic_eq", value: "timer" },
        { displayName: "Weather", icon: "graphic_eq", value: "weather" }
    ]
    readonly property var wordOptions: bundledWords.concat(trained.map(t => ({ displayName: t.phrase, icon: "person", value: "custom:" + t.name })))
    readonly property var micOptions: [{ displayName: Translation.tr("System default"), icon: "settings", value: "" }]
        .concat(mics.map(m => ({ displayName: m.description || m.name, icon: "mic", value: m.name })))

    function set(key, value) {   // write only real changes (the switches and sliders fire on load)
        if (page.cfg[key] !== value) page.cfg[key] = value;
    }

    function onTrainLine(line) {
        let m;
        try { m = JSON.parse(line); } catch (e) { return; }
        trainStep = m.step;
        if (m.msg !== undefined) trainMsg = m.msg;
        if (m.i !== undefined) trainI = m.i;
        if (m.n !== undefined) trainN = m.n;
        if (m.level !== undefined) {
            trainLevel = m.level;
            trainHistory = trainHistory.slice(1).concat([m.level]);
        }
        if (m.step === "done") {
            const good = m.recall >= 0.6;
            trainResult = good
                ? Translation.tr("Done. “%1” catches %2% of test voices, with %3% false wakes. It is now your wake word.")
                    .arg(m.phrase).arg(Math.round(m.recall * 100)).arg(Math.round(m.falseAlarm * 100))
                : Translation.tr("Done, but “%1” was caught only %2% of the time in tests (%3% false wakes). Try a longer phrase, speak clearly and train again. It is saved: pick it below to use it anyway.")
                    .arg(m.phrase).arg(Math.round(m.recall * 100)).arg(Math.round(m.falseAlarm * 100));
            if (good) page.set("wakeWord", "custom:" + m.name);
        } else if (m.step === "error") {
            trainResult = m.msg;
        }
    }

    function startTraining() {
        trainPhrase = phraseField.text.trim();
        trainName = trainPhrase.toLowerCase().replace(/[^a-z0-9]+/g, "_").replace(/^_+|_+$/g, "");
        if (trainName === "") return;
        trainResult = "";
        trainStep = "start";
        trainMsg = Translation.tr("Getting ready…");
        trainHistory = new Array(18).fill(0);
        training = true;
        trainProc.running = true;
    }

    Component.onCompleted: {
        VoiceAssistant.pageOpen = true;
        micProc.running = true;
        listProc.running = true;
    }
    Component.onDestruction: {
        VoiceAssistant.pageOpen = false;
        VoiceAssistant.meterWanted = false;
        VoiceAssistant.pauseWanted = false;
    }
    // the daemon must not wake on your phrase while you are recording it
    Binding { target: VoiceAssistant; property: "pauseWanted"; value: page.training }

    Process {
        id: micProc
        command: ["pactl", "-f", "json", "list", "sources"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.mics = JSON.parse(text).filter(s => !s.name.endsWith(".monitor"))
                        .map(s => ({ name: s.name, description: s.description }));
                } catch (e) { page.mics = []; }
            }
        }
    }
    Process {
        id: listProc
        command: [`${page.vaDir}/venv/bin/python`, `${page.vaDir}/voice-train.py`, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { page.trained = JSON.parse(text); } catch (e) { page.trained = []; }
            }
        }
    }
    Process {
        id: deleteProc
        property string target: ""
        command: [`${page.vaDir}/venv/bin/python`, `${page.vaDir}/voice-train.py`, "delete", target]
        onExited: listProc.running = true
    }
    Process {
        id: trainProc
        command: [`${page.vaDir}/venv/bin/python`, `${page.vaDir}/voice-train.py`, "train",
                  "--name", page.trainName, "--phrase", page.trainPhrase, "--source", page.cfg.micSource]
        stdout: SplitParser {
            onRead: data => page.onTrainLine(data)
        }
        onExited: (code, status) => {
            page.training = false;
            if (page.trainResult === "") page.trainResult = Translation.tr("Training stopped.");
            listProc.running = true;
        }
    }

    // ============================================================================================ status + on/off
    ContentSection {
        icon: "mic"
        title: Translation.tr("Voice assistant")

        ConfigSwitch {
            buttonIcon: "hearing"
            text: Translation.tr("Listen for the wake word")
            checked: page.cfg.enabled
            onCheckedChanged: page.set("enabled", checked)
        }
        RowLayout {
            Layout.leftMargin: 8
            spacing: 8
            MaterialSymbol {
                text: VoiceAssistant.connected ? "check_circle" : "error"
                iconSize: Appearance.font.pixelSize.larger
                color: VoiceAssistant.connected ? Appearance.m3colors.m3primary : Appearance.m3colors.m3error
            }
            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                color: Appearance.colors.colSubtext
                text: VoiceAssistant.connected
                    ? (page.cfg.enabled ? Translation.tr("Running. Say the wake word, then your question.") : Translation.tr("Running, but listening is off."))
                    : Translation.tr("The voice assistant service is not running. Start it with: systemctl --user enable --now voice-assistant")
            }
        }
    }

    // ============================================================================================ wake word
    ContentSection {
        icon: "record_voice_over"
        title: Translation.tr("Words to say")

        StyledText {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: Appearance.colors.colSubtext
            text: Translation.tr("Say this and the assistant starts listening. Your own words (made below) appear in this list too.")
        }
        ConfigSelectionArray {
            currentValue: page.cfg.wakeWord
            onSelected: newValue => page.set("wakeWord", newValue)
            options: page.wordOptions
        }
        ConfigSlider {
            Layout.topMargin: 6
            text: Translation.tr("Strictness (%)")
            buttonIcon: "tune"
            usePercentTooltip: false
            from: 20
            to: 95
            stopIndicatorValues: [50]
            value: page.cfg.threshold
            onValueChanged: page.set("threshold", Math.round(value))
        }
        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: 8
            wrapMode: Text.Wrap
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
            text: Translation.tr("Higher: fewer false wakes, but you may need to say it twice. Your own words always need at least 75%.")
        }
    }

    // ============================================================================================ microphone
    ContentSection {
        icon: "settings_voice"
        title: Translation.tr("Microphone")

        ConfigSelectionArray {
            currentValue: page.cfg.micSource
            onSelected: newValue => page.set("micSource", newValue)
            options: page.micOptions
        }
        RippleButtonWithIcon {
            Layout.fillWidth: true
            Layout.topMargin: 6
            buttonRadius: Appearance.rounding.small
            materialIcon: VoiceAssistant.meterWanted ? "stop" : "equalizer"
            mainText: VoiceAssistant.meterWanted ? Translation.tr("Stop test") : Translation.tr("Test microphone")
            onClicked: VoiceAssistant.meterWanted = !VoiceAssistant.meterWanted
        }
        ColumnLayout {   // live level: speak and the bar should jump well above the room's noise
            visible: VoiceAssistant.meterWanted
            Layout.fillWidth: true
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            spacing: 4
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 14
                radius: 7
                color: Appearance.colors.colSecondaryContainer
                Rectangle {
                    width: Math.max(14, parent.width * VoiceAssistant.meterLevel)
                    height: parent.height
                    radius: 7
                    color: Appearance.m3colors.m3primary
                    Behavior on width { NumberAnimation { duration: 80 } }
                }
            }
            StyledText {
                color: Appearance.colors.colSubtext
                font.pixelSize: Appearance.font.pixelSize.smaller
                text: Translation.tr("Room noise %1 · wake word score %2%").arg(Math.round(VoiceAssistant.meterFloor)).arg(Math.round(VoiceAssistant.meterScore * 100))
            }
        }
    }

    // ============================================================================================ your own word
    ContentSection {
        icon: "graphic_eq"
        title: Translation.tr("Your own wake word")

        StyledText {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: Appearance.colors.colSubtext
            text: Translation.tr("Type any phrase, say it 6 times, then talk normally for 15 seconds. It learns your voice and your microphone (about 5 minutes). A phrase of two or three syllables or more works best.")
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            MaterialTextField {
                id: phraseField
                Layout.fillWidth: true
                placeholderText: Translation.tr("Phrase, for example: Hello AI")
                enabled: !page.training
                onAccepted: if (!page.training) page.startTraining()
            }
            RippleButtonWithIcon {
                enabled: !page.training && phraseField.text.trim().length > 1
                buttonRadius: Appearance.rounding.small
                materialIcon: "model_training"
                mainText: Translation.tr("Train")
                onClicked: page.startTraining()
            }
        }
        Rectangle {   // training progress
            visible: page.training || page.trainResult !== ""
            Layout.fillWidth: true
            implicitHeight: trainCol.implicitHeight + 24
            radius: Appearance.rounding.normal
            color: Appearance.colors.colPrimaryContainer
            ColumnLayout {
                id: trainCol
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 12 }
                spacing: 8
                StyledText {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    font.pixelSize: Appearance.font.pixelSize.larger
                    color: Appearance.colors.colOnPrimaryContainer
                    text: page.training ? page.trainMsg : page.trainResult
                }
                StyledText {
                    visible: page.training && page.trainStep === "take"
                    color: Appearance.colors.colOnPrimaryContainer
                    text: Translation.tr("Recording %1 of %2").arg(page.trainI).arg(page.trainN)
                }
                StyledText {
                    visible: page.training && (page.trainStep === "synth" || page.trainStep === "embed" || page.trainStep === "fit" || page.trainStep === "download")
                    color: Appearance.colors.colOnPrimaryContainer
                    text: page.trainStep === "synth" ? Translation.tr("%1 of %2").arg(page.trainI).arg(page.trainN) : Translation.tr("This takes a few minutes. You can close Settings.")
                }
                Row {   // your voice, while it records
                    visible: page.training && (page.trainStep === "quiet" || page.trainStep === "take" || page.trainStep === "talk")
                    spacing: 3
                    Repeater {
                        model: 18
                        Rectangle {
                            required property int index
                            width: 3
                            radius: 1.5
                            anchors.verticalCenter: parent.verticalCenter
                            height: 3 + (page.trainHistory[index] ?? 0) * 26
                            color: Appearance.colors.colOnPrimaryContainer
                            opacity: 0.45 + 0.55 * index / 17
                            Behavior on height { NumberAnimation { duration: 70 } }
                        }
                    }
                }
                RippleButtonWithIcon {
                    visible: page.training
                    buttonRadius: Appearance.rounding.small
                    materialIcon: "close"
                    mainText: Translation.tr("Cancel")
                    onClicked: trainProc.running = false
                }
            }
        }
        Repeater {   // the words you trained
            model: page.trained
            RowLayout {
                required property var modelData
                Layout.fillWidth: true
                Layout.leftMargin: 8
                spacing: 10
                MaterialSymbol {
                    text: "person"
                    iconSize: Appearance.font.pixelSize.larger
                    color: Appearance.colors.colOnSecondaryContainer
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    StyledText {
                        text: modelData.phrase
                        color: Appearance.colors.colOnSecondaryContainer
                    }
                    StyledText {
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                        text: Translation.tr("Trained %1 · caught %2% in tests · %3% false wakes").arg(modelData.created)
                            .arg(Math.round(modelData.recall * 100)).arg(Math.round(modelData.falseAlarm * 100))
                    }
                }
                RippleButtonWithIcon {
                    enabled: page.cfg.wakeWord !== "custom:" + modelData.name
                    buttonRadius: Appearance.rounding.small
                    materialIcon: "check"
                    mainText: page.cfg.wakeWord === "custom:" + modelData.name ? Translation.tr("In use") : Translation.tr("Use")
                    onClicked: page.set("wakeWord", "custom:" + modelData.name)
                }
                RippleButton {
                    buttonRadius: Appearance.rounding.full
                    implicitWidth: 36
                    implicitHeight: 36
                    onClicked: {
                        if (page.cfg.wakeWord === "custom:" + modelData.name) page.set("wakeWord", "hey_jarvis");
                        deleteProc.target = modelData.name;
                        deleteProc.running = true;
                    }
                    contentItem: MaterialSymbol {
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        text: "delete"
                        iconSize: 20
                    }
                }
            }
        }
    }

    // ============================================================================================ answers
    ContentSection {
        icon: "forum"
        title: Translation.tr("Answers")

        ConfigSwitch {
            buttonIcon: "equalizer"
            text: Translation.tr("Show the moving-lines widget in the bar")
            checked: page.cfg.showWidget
            onCheckedChanged: page.set("showWidget", checked)
        }
        ConfigSwitch {
            buttonIcon: "chat"
            text: Translation.tr("Open the quick chat when I ask by voice (shortcut: Super+Ctrl+A)")
            checked: page.cfg.chatOnVoice
            onCheckedChanged: page.set("chatOnVoice", checked)
        }
        ConfigSwitch {
            buttonIcon: "notifications"
            text: Translation.tr("Also show the answer as a notification")
            checked: page.cfg.notifyAnswer
            onCheckedChanged: page.set("notifyAnswer", checked)
        }
        ConfigSwitch {
            buttonIcon: "volume_up"
            text: Translation.tr("Read the answer aloud")
            checked: page.cfg.speak
            onCheckedChanged: page.set("speak", checked)
        }
        ConfigSlider {
            text: Translation.tr("Voice volume (%)")
            buttonIcon: "volume_down"
            usePercentTooltip: false
            from: 10
            to: 100
            value: page.cfg.volume
            onValueChanged: page.set("volume", Math.round(value))
        }
        ConfigSpinBox {
            icon: "timer"
            text: Translation.tr("Answer stays in the bar (seconds)")
            from: 2
            to: 60
            stepSize: 1
            value: page.cfg.answerSeconds
            onValueChanged: page.set("answerSeconds", value)
        }
        ConfigSpinBox {
            icon: "hourglass_bottom"
            text: Translation.tr("Wait after you stop talking (ms)")
            from: 500
            to: 3000
            stepSize: 100
            value: page.cfg.endSilenceMs
            onValueChanged: page.set("endSilenceMs", value)
        }
    }

    ContentSection {
        icon: "neurology"
        title: Translation.tr("Brains")

        ContentSubsection {
            title: Translation.tr("Claude model")
            ConfigSelectionArray {
                currentValue: page.cfg.claudeModel
                onSelected: newValue => page.set("claudeModel", newValue)
                options: [
                    { displayName: Translation.tr("Haiku (fast)"), icon: "bolt", value: "haiku" },
                    { displayName: "Sonnet", icon: "balance", value: "sonnet" },
                    { displayName: Translation.tr("Opus (smartest)"), icon: "psychology", value: "opus" }
                ]
            }
        }
        ContentSubsection {
            title: Translation.tr("Speech recognition")
            ConfigSelectionArray {
                currentValue: page.cfg.whisperModel
                onSelected: newValue => page.set("whisperModel", newValue)
                options: [
                    { displayName: Translation.tr("Tiny (fastest)"), icon: "bolt", value: "tiny.en" },
                    { displayName: Translation.tr("Base"), icon: "balance", value: "base.en" },
                    { displayName: Translation.tr("Small (most accurate)"), icon: "psychology", value: "small.en" }
                ]
            }
        }
        MaterialTextArea {
            Layout.fillWidth: true
            placeholderText: Translation.tr("Extra instructions for the answers, for example: answer in Spanish")
            text: page.cfg.extraPrompt
            wrapMode: TextEdit.Wrap
            onTextChanged: Qt.callLater(() => page.set("extraPrompt", text))
        }
    }
}
