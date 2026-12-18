import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.modules.common
import qs.modules.common.widgets

// One conversation of a messaging notification (WhatsApp, ...), in the same chat style as PhoneChatView: oldest first, mine
// on the right, day separators, sender names in groups. Reply box at the bottom when the notification can be answered.
// `store` is the PhoneNotifStore; data comes from NectarLink's /v1/page (see store.openThread).
Item {
    id: tv
    required property var store
    property alias input: field

    function whenText(ts) { return Qt.formatTime(new Date(ts * 1000), "h:mm AP") }
    function dayText(ts) {
        const d = new Date(ts * 1000), n = new Date()
        const day = x => new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime()
        const diff = Math.round((day(n) - day(d)) / 86400000)
        return diff === 0 ? qsTr("Today") : diff === 1 ? qsTr("Yesterday") : Qt.formatDate(d, "dddd, MMMM d")
    }
    function newDay(ts, prev) { return prev <= 0 || new Date(ts * 1000).toDateString() !== new Date(prev * 1000).toDateString() }
    function send() { const t = field.text.trim(); if (t === "") return; store.replyThread(t); field.text = "" }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        Rectangle {   // an error, or "loading"
            visible: tv.store.threadError !== "" || (tv.store.threadBusy && tv.store.thread.count === 0)
            Layout.fillWidth: true
            implicitHeight: noteText.implicitHeight + 16
            radius: Appearance.rounding.small
            color: Appearance.colors.colLayer2
            StyledText {
                id: noteText
                anchors { fill: parent; margins: 8 }
                wrapMode: Text.Wrap
                text: tv.store.threadError !== "" ? tv.store.threadError : qsTr("Loading the conversation…")
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 4
            model: tv.store.thread
            boundsBehavior: Flickable.StopAtBounds
            // follows new messages while at the bottom; scrolling up to read stops it
            property bool following: true
            readonly property bool nearEnd: contentY + height >= contentHeight - 24
            onCountChanged: if (following) Qt.callLater(positionViewAtEnd)
            onHeightChanged: if (following) Qt.callLater(positionViewAtEnd)
            onContentHeightChanged: if (following) Qt.callLater(positionViewAtEnd)
            onMovementEnded: following = nearEnd
            onFlickEnded: following = nearEnd
            onDraggingChanged: if (!dragging) following = nearEnd
            Component.onCompleted: Qt.callLater(positionViewAtEnd)
            WheelHandler {
                blocking: false
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: evalTimer.restart()
            }
            Timer { id: evalTimer; interval: 120; onTriggered: list.following = list.nearEnd }

            delegate: Column {
                id: row
                required property int index
                required property string who
                required property string text
                required property double when
                required property bool outgoing
                required property double prev
                readonly property bool mine: outgoing
                // a group: the sender's name above the first of their messages in a row
                readonly property bool showWho: !mine && who !== "" && (index === 0 || tv.store.thread.get(index - 1).outgoing || tv.store.thread.get(index - 1).who !== who || tv.newDay(when, prev))
                width: list.width
                spacing: 2

                StyledText {
                    visible: tv.newDay(row.when, row.prev)
                    width: parent.width
                    height: visible ? implicitHeight + 10 : 0
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: tv.dayText(row.when)
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
                StyledText {
                    visible: row.showWho
                    leftPadding: 6
                    text: row.who
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.weight: Font.Medium
                    color: Appearance.colors.colSubtext
                }
                Item {
                    width: parent.width
                    height: bubble.height
                    Rectangle {
                        id: bubble
                        anchors { right: row.mine ? parent.right : undefined; left: row.mine ? undefined : parent.left }
                        width: Math.max(contentCol.implicitWidth + 24, 64)
                        height: contentCol.implicitHeight + 16
                        radius: 16
                        color: row.mine ? Appearance.colors.colPrimaryContainer : Appearance.colors.colLayer2
                        Column {
                            id: contentCol
                            x: 12; y: 8
                            spacing: 4
                            TextEdit {
                                width: Math.min(implicitWidth, list.width - 100)
                                text: row.text
                                readOnly: true
                                selectByMouse: true
                                wrapMode: TextEdit.Wrap
                                textFormat: TextEdit.PlainText
                                font.pixelSize: Appearance.font.pixelSize.normal
                                font.family: Appearance.font.family.main
                                color: row.mine ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnLayer2
                                selectionColor: Appearance.colors.colPrimary
                            }
                            StyledText {
                                text: tv.whenText(row.when)
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                color: row.mine ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colSubtext
                                opacity: 0.7
                            }
                        }
                    }
                }
            }
        }

        // reply: sent through the notification's own reply action
        Rectangle {
            visible: tv.store.threadReplyAction !== ""
            Layout.fillWidth: true
            implicitHeight: 42
            radius: Appearance.rounding.full
            color: Appearance.colors.colLayer2
            border.width: field.activeFocus ? 1 : 0
            border.color: Appearance.colors.colPrimary
            RowLayout {
                anchors { fill: parent; leftMargin: 14; rightMargin: 6 }
                spacing: 2
                StyledTextInput {
                    id: field
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    focus: true
                    maximumLength: 8192
                    onAccepted: tv.send()
                    StyledText {
                        visible: field.text === ""
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("Reply in %1").arg(tv.store.threadAppName)
                        color: Appearance.colors.colSubtext
                    }
                }
                RippleButton {
                    implicitWidth: 30; implicitHeight: 30
                    buttonRadius: Appearance.rounding.full
                    colBackground: field.text.trim() !== "" ? Appearance.colors.colPrimary : "transparent"
                    colBackgroundHover: Appearance.colors.colPrimaryHover
                    enabled: field.text.trim() !== ""
                    onClicked: tv.send()
                    contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; text: "send"; iconSize: Appearance.font.pixelSize.larger; color: field.text.trim() !== "" ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2; opacity: parent.enabled ? 1 : 0.5 }
                }
            }
        }
    }
}
