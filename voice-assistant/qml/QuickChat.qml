pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

/**
 * Quick AI chat (ii-dev/voice-assistant). A text box over the bar's media spot with the chat dropping down below it,
 * like the media controls. Typed and spoken questions share one stored history (va_chat.py), until "New chat".
 * Open: shortcut (SUPER+CTRL+A), `qs -c ii ipc call quickChat toggle`, or automatically when you ask by voice.
 */
Scope {
    id: root

    readonly property string vaDir: Quickshell.env("VOICE_DIR") || `${Quickshell.env("HOME")}/.local/share/voice-assistant`
    readonly property string chatPath: Quickshell.env("VOICE_CHAT_FILE") || `${Quickshell.env("HOME")}/.local/state/voice-assistant/chat.json`
    readonly property real boxWidth: 440   // chat dropdown width; the text box itself is media-widget sized
    property var messages: []
    readonly property bool busy: askProc.running || VoiceAssistant.state === "thinking"

    function reload() { chatFile.reload(); }
    function send(text) {
        const t = text.trim();
        if (t.length === 0 || askProc.running) return;
        askProc.command = [`${vaDir}/venv/bin/python`, `${vaDir}/va_chat.py`, "ask", t];
        askProc.running = true;
    }
    function newChat() {
        clearProc.running = true;
        messages = [];
    }

    Process { id: askProc; onRunningChanged: if (!running) root.reload() }
    Process { id: clearProc; command: [`${root.vaDir}/venv/bin/python`, `${root.vaDir}/va_chat.py`, "clear"]; onRunningChanged: if (!running) root.reload() }
    FileView {
        id: chatFile
        path: root.chatPath
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try { root.messages = JSON.parse(text()); } catch (e) { root.messages = []; }
        }
        onLoadFailed: root.messages = []
    }

    Loader {
        active: VoiceAssistant.chatOpen
        sourceComponent: PanelWindow {
            id: win
            visible: true
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            color: "transparent"
            implicitWidth: root.boxWidth + 20
            implicitHeight: column.implicitHeight + Appearance.sizes.elevationMargin
            WlrLayershell.namespace: "quickshell:quickChat"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
            anchors { top: true; left: true }
            margins {
                // the text box sits exactly over the media widget of the bar
                top: (Appearance.sizes.barHeight - inputRow.height) / 2
                left: (win.screen.width / 2) - (Appearance.sizes.osdWidth / 2) - Appearance.sizes.mediaControlsWidth
            }
            mask: Region { item: column }

            Component.onCompleted: { GlobalFocusGrab.addDismissable(win); focusTimer.start(); }
            Component.onDestruction: GlobalFocusGrab.removeDismissable(win)
            Connections {
                target: GlobalFocusGrab
                function onDismissed() { VoiceAssistant.chatOpen = false; }
            }
            Timer { id: focusTimer; interval: 80; onTriggered: input.forceActiveFocus() }

            ColumnLayout {
                id: column
                width: root.boxWidth
                spacing: 4

                // ---- text box (takes the place of the media title)
                Rectangle {
                    id: inputRow
                    Layout.fillWidth: true
                    implicitHeight: 38
                    radius: height / 2
                    color: "#0d0d0d"
                    border.width: 1
                    border.color: "#3a3a3a"

                    RowLayout {
                        anchors { fill: parent; leftMargin: 8; rightMargin: 6 }
                        spacing: 8
                        Rectangle {
                            implicitWidth: 26; implicitHeight: 26; radius: 13
                            color: "#ffffff"
                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: root.busy ? "more_horiz" : "chat"
                                iconSize: 16
                                color: "#0d0d0d"
                            }
                        }
                        TextInput {
                            id: input
                            Layout.fillWidth: true
                            clip: true
                            color: "#ffffff"
                            selectionColor: "#ffffff"
                            selectedTextColor: "#0d0d0d"
                            font.family: Appearance.font.family.main
                            font.pixelSize: Appearance.font.pixelSize.normal
                            enabled: !askProc.running
                            onAccepted: { root.send(text); text = ""; }
                            Keys.onEscapePressed: VoiceAssistant.chatOpen = false
                            Text {
                                visible: input.text.length === 0
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.busy ? Translation.tr("Thinking…") : Translation.tr("Ask anything, or just say it")
                                color: "#9a9a9a"
                                font: input.font
                            }
                        }
                        RippleButton {   // new chat: round, dark hover, "edit_square" like other chat apps
                            implicitWidth: 30; implicitHeight: 30
                            buttonRadius: 15
                            visible: root.messages.length > 0
                            colBackground: "transparent"
                            colBackgroundHover: "#2b2b2b"
                            colRipple: "#3d3d3d"
                            onClicked: { root.newChat(); input.forceActiveFocus(); }
                            contentItem: MaterialSymbol {
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                text: "edit_square"
                                iconSize: 18
                                color: "#ffffff"
                            }
                            StyledToolTip { y: parent.height + 10; text: Translation.tr("New chat (forget this conversation)") }
                        }
                    }
                }

                // ---- conversation (drops down like the media controls: layer0 card, shadow, screen-matched rounding)
                Item {
                    id: dropdownWrap
                    Layout.fillWidth: true
                    visible: root.messages.length > 0 || root.busy
                    implicitHeight: dropdown.implicitHeight + Appearance.sizes.elevationMargin

                    StyledRectangularShadow { target: dropdown }
                    Rectangle {
                        id: dropdown
                        anchors { left: parent.left; right: parent.right; top: parent.top }
                        implicitHeight: Math.min(420, list.contentHeight + 28)
                        radius: Appearance.rounding.screenRounding - Appearance.sizes.hyprlandGapsOut + 1
                        color: Appearance.colors.colLayer0
                        border.width: 1
                        border.color: Appearance.colors.colLayer0Border
                        clip: true

                        ListView {
                            id: list
                            anchors { fill: parent; margins: 14 }
                            spacing: 12
                            boundsBehavior: Flickable.StopAtBounds
                            model: root.messages.concat(root.busy ? [{ role: "pending", text: "" }] : [])
                            onCountChanged: Qt.callLater(() => list.positionViewAtEnd())
                            onContentHeightChanged: Qt.callLater(() => list.positionViewAtEnd())
                            ScrollBar.vertical: StyledScrollBar {}
                            delegate: Item {
                                id: row
                                required property var modelData
                                readonly property bool mine: modelData.role === "user"
                                width: ListView.view.width
                                implicitHeight: mine ? bubble.implicitHeight : answer.implicitHeight

                                // your message: tonal bubble on the right
                                Rectangle {
                                    id: bubble
                                    visible: row.mine
                                    anchors.right: parent.right
                                    width: Math.min(row.width * 0.85, mineLabel.implicitWidth + 28)
                                    implicitHeight: mineLabel.implicitHeight + 16
                                    radius: Appearance.rounding.normal
                                    color: Appearance.colors.colSecondaryContainer
                                    StyledText {
                                        id: mineLabel
                                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 14 }
                                        wrapMode: Text.Wrap
                                        text: row.modelData.text
                                        color: Appearance.colors.colOnSecondaryContainer
                                    }
                                }
                                // the answer: plain text on the card, no box
                                StyledText {
                                    id: answer
                                    visible: !row.mine
                                    anchors { left: parent.left; right: parent.right; rightMargin: 6 }
                                    wrapMode: Text.Wrap
                                    textFormat: Text.MarkdownText
                                    lineHeight: 1.15
                                    text: row.modelData.role === "pending" ? "…" : row.modelData.text
                                    color: Appearance.colors.colOnLayer0
                                    onLinkActivated: link => Qt.openUrlExternally(link)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "quickChat"
        function toggle(): void { VoiceAssistant.chatOpen = !VoiceAssistant.chatOpen; }
        function open(): void { VoiceAssistant.chatOpen = true; }
        function close(): void { VoiceAssistant.chatOpen = false; }
        function send(text: string): void { VoiceAssistant.chatOpen = true; root.send(text); }
    }
    GlobalShortcut {
        name: "quickChatToggle"
        description: "Toggles the quick AI chat"
        onPressed: VoiceAssistant.chatOpen = !VoiceAssistant.chatOpen
    }
}
