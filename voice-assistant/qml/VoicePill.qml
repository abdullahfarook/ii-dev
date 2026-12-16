import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.services

/**
 * Voice assistant pill. Sits on top of the bar's media widget (Media.qml patches it in) and replaces it while the
 * assistant listens (bars that follow your voice, like a voice-recorder), thinks (a slow wave) and answers (the text).
 */
Item {
    id: root
    readonly property bool shown: VoiceAssistant.pillShown
    readonly property string state: VoiceAssistant.state
    readonly property bool answering: root.state === "answer"
    readonly property int maxBars: 18
    // fewer lines in a narrow spot, so the text always has room: icon 22 + paddings ~56, each line 6 px
    readonly property real textMin: answering ? 0 : (state === "thinking" ? 110 : 72)
    readonly property int barCount: Math.max(4, Math.min(maxBars, Math.floor((width - 56 - textMin) / 6)))
    readonly property real maxBarHeight: height - 14
    property var history: new Array(maxBars).fill(0)
    property real phase: 0

    opacity: shown ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.InOutCubic } }

    // ~14 samples a second: the bars scroll left, newest on the right
    Timer {
        interval: 70
        repeat: true
        running: root.shown && !root.answering
        onTriggered: {
            root.phase += 0.35;
            const v = root.state === "listening"
                ? Math.min(1, VoiceAssistant.level * (0.85 + 0.3 * Math.random()))
                : 0.22 + 0.16 * Math.sin(root.phase);       // thinking: a slow wave
            root.history = root.history.slice(1).concat([v]);
        }
    }
    onShownChanged: if (shown) history = new Array(maxBars).fill(0)

    Rectangle {
        id: capsule
        anchors {
            fill: parent
            topMargin: 3
            bottomMargin: 3
            leftMargin: 2
            rightMargin: 2
        }
        radius: height / 2
        color: Appearance.colors.colPrimaryContainer
        scale: root.shown ? 1 : 0.92
        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }

        RowLayout {
            anchors {
                fill: parent
                leftMargin: 6
                rightMargin: 12
            }
            spacing: 8

            Rectangle {   // round icon, same place and size as the media widget's
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 22
                implicitHeight: 22
                radius: 11
                color: Appearance.colors.colOnPrimaryContainer
                MaterialSymbol {
                    anchors.centerIn: parent
                    fill: 1
                    iconSize: Appearance.font.pixelSize.normal
                    color: Appearance.colors.colPrimaryContainer
                    text: root.answering ? (VoiceAssistant.speaking ? "volume_up" : "check")
                        : root.state === "thinking" ? "more_horiz" : "mic"
                }
                // a soft ring that breathes with the voice
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width + 10 * (root.state === "listening" ? VoiceAssistant.level : 0)
                    height: width
                    radius: width / 2
                    color: "transparent"
                    border.width: 2
                    border.color: Appearance.colors.colOnPrimaryContainer
                    opacity: 0.35
                    visible: root.state === "listening"
                    Behavior on width { NumberAnimation { duration: 80 } }
                }
            }

            Row {   // the moving lines
                id: bars
                visible: !root.answering
                Layout.alignment: Qt.AlignVCenter
                spacing: 3
                Repeater {
                    model: root.barCount
                    Rectangle {
                        required property int index
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3
                        radius: 1.5
                        height: 3 + (root.history[index + root.maxBars - root.barCount] ?? 0) * (root.maxBarHeight - 3)
                        color: Appearance.colors.colOnPrimaryContainer
                        opacity: 0.45 + 0.55 * index / Math.max(1, root.barCount - 1)   // older bars fade
                        Behavior on height { NumberAnimation { duration: 70 } }
                    }
                }
            }

            StyledText {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                elide: Text.ElideRight
                color: Appearance.colors.colOnPrimaryContainer
                font.pixelSize: Appearance.font.pixelSize.small
                text: root.answering ? VoiceAssistant.text
                    : root.state === "thinking" ? (VoiceAssistant.text !== "" ? VoiceAssistant.text : Translation.tr("Thinking…"))
                    : Translation.tr("Listening…")
            }
        }
    }

    MouseArea {   // click closes an answer early; hover reads it in full
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.shown
        onClicked: VoiceAssistant.dismiss()
        StyledToolTip {
            extraVisibleCondition: ma.containsMouse && root.answering
            text: (VoiceAssistant.question !== "" ? "“" + VoiceAssistant.question + "”\n\n" : "") + VoiceAssistant.text
        }
    }
}
