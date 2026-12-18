import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.modules.common
import qs.modules.common.widgets

// The chat with the phone (NectarLink's Chat page): notes and the files that went between the two, oldest first, mine on
// the right. Write a note below (Enter sends), attach files (they go to the phone), edit or delete my own notes, click a
// picture to enlarge it and a file to open it. `store` is the PhoneNotifStore; the data comes from NectarLink's /v1/chat.
Item {
    id: cv
    required property var store
    signal openPicture(string url)
    property string editId: ""          // the note being changed ("" = writing a new one)
    property alias listView: list
    property alias input: field

    // Esc: leaves the edit first; false = nothing to do here (the panel goes back to the list)
    function handleEscape() {
        if (editId !== "") { editId = ""; field.text = ""; return true }
        return false
    }
    function sendNow() {
        const t = field.text.trim()
        if (t === "") return
        if (editId !== "") { store.editChat(editId, t); editId = ""; field.text = "" }
        else { store.sendChat(t); field.text = "" }
    }
    function startEdit(noteId, text) { editId = noteId; field.text = text; field.cursorPosition = text.length; field.forceActiveFocus() }
    function whenText(ts) { return Qt.formatTime(new Date(ts * 1000), "h:mm AP") }
    function dayText(ts) {
        const d = new Date(ts * 1000), n = new Date()
        const day = x => new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime()
        const diff = Math.round((day(n) - day(d)) / 86400000)
        return diff === 0 ? qsTr("Today") : diff === 1 ? qsTr("Yesterday") : Qt.formatDate(d, "dddd, MMMM d")
    }
    function newDay(ts, prev) { return prev <= 0 || new Date(ts * 1000).toDateString() !== new Date(prev * 1000).toDateString() }

    Connections {
        target: cv.store
        function onChatSendFailed(text) { field.text = text }
        function onPastePlain() { if (field.activeFocus) field.paste() }   // not sent: the text goes back in the box
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        // not paired / old app / offline
        Rectangle {
            visible: cv.store.chatApiMissing || !cv.store.chatSupported || !cv.store.phoneOnline
            Layout.fillWidth: true
            implicitHeight: noteText.implicitHeight + 16
            radius: Appearance.rounding.small
            color: Appearance.colors.colLayer2
            StyledText {
                id: noteText
                anchors { fill: parent; margins: 8 }
                wrapMode: Text.Wrap
                text: cv.store.chatApiMissing ? qsTr("This NectarLink build has no chat API yet. Install the patched build (nectarlink-api/install.sh).")
                    : !cv.store.chatSupported ? qsTr("Update NectarLink on the phone to chat.") : qsTr("The phone is offline. Notes you write now will not be sent.")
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
            model: cv.store.chat
            boundsBehavior: Flickable.StopAtBounds
            // opens at the newest note and keeps following new ones while the reader is at the bottom; scrolling up to read
            // stops it (a new note then never pulls the view away), scrolling back down to the end starts it again
            property bool following: true
            readonly property bool nearEnd: contentY + height >= contentHeight - 24
            function stick() { positionViewAtEnd() }
            function evaluate() { following = nearEnd }
            onCountChanged: if (following) Qt.callLater(stick)
            onHeightChanged: if (following) Qt.callLater(stick)
            onContentHeightChanged: if (following) Qt.callLater(stick)   // pictures load after the rows exist
            onMovementEnded: evaluate()
            onFlickEnded: evaluate()
            onDraggingChanged: if (!dragging) evaluate()
            Component.onCompleted: Qt.callLater(stick)
            WheelHandler {   // the wheel: look again a moment after it stops
                blocking: false
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: evalTimer.restart()
            }
            Timer { id: evalTimer; interval: 120; onTriggered: list.evaluate() }
            header: Item {
                width: list.width
                height: cv.store.chatHasMore ? 36 : 0
                visible: cv.store.chatHasMore
                RippleButton {
                    anchors.centerIn: parent
                    implicitWidth: olderText.implicitWidth + 24; implicitHeight: 28
                    buttonRadius: Appearance.rounding.full
                    colBackground: Appearance.colors.colLayer2
                    colBackgroundHover: Appearance.colors.colLayer2Hover
                    onClicked: cv.store.loadMoreChat()
                    contentItem: StyledText { id: olderText; text: qsTr("Older"); horizontalAlignment: Text.AlignHCenter; font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnLayer2 }
                }
            }
            delegate: Column {
                id: row
                required property string kind
                required property string noteId
                required property string text
                required property bool incoming
                required property double timestamp
                required property double prev
                required property string title
                required property string size
                required property string thumbUrl
                required property string media
                required property string mediaUrl
                required property string path
                required property bool canOpen
                readonly property bool mine: !incoming
                readonly property bool isNote: kind === "note"
                width: list.width
                spacing: 2

                StyledText {   // a new day
                    visible: cv.newDay(row.timestamp, row.prev)
                    width: parent.width
                    height: visible ? implicitHeight + 10 : 0
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: cv.dayText(row.timestamp)
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }

                Item {
                    width: parent.width
                    height: bubble.height
                    HoverHandler { id: rowHover }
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
                            // a note
                            TextEdit {
                                visible: row.isNote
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
                            // a picture shown in place
                            Image {
                                visible: !row.isNote && row.media === "image" && row.mediaUrl !== ""
                                width: visible ? Math.min(220, list.width - 100) : 0
                                height: visible && implicitWidth > 0 ? width * implicitHeight / implicitWidth : 0
                                source: visible ? row.mediaUrl : ""
                                sourceSize.width: 440
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: cv.openPicture(row.mediaUrl) }
                            }
                            // any other file
                            Row {
                                visible: !row.isNote
                                spacing: 8
                                MaterialSymbol {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: row.kind === "recording" ? "mic" : row.kind === "photo" ? "image" : "draft"
                                    iconSize: Appearance.font.pixelSize.huge
                                    color: row.mine ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnLayer2
                                }
                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    StyledText {
                                        width: Math.min(implicitWidth, list.width - 150)
                                        text: row.title
                                        elide: Text.ElideMiddle
                                        font.weight: Font.Medium
                                        color: row.mine ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnLayer2
                                    }
                                    StyledText {
                                        visible: row.size !== ""
                                        text: row.size
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: row.mine ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colSubtext
                                        opacity: 0.8
                                    }
                                }
                            }
                        }
                        MouseArea {   // a file opens on click (notes keep their text selectable)
                            anchors.fill: parent
                            enabled: !row.isNote && row.canOpen && row.media !== "image"
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: cv.store.openFile(row.path)
                        }
                    }
                    // edit / delete: my own notes, on hover, beside the bubble
                    Row {
                        visible: row.mine && row.isNote && rowHover.hovered
                        anchors { right: bubble.left; rightMargin: 4; verticalCenter: bubble.verticalCenter }
                        Repeater {
                            model: [{ "s": "edit", "t": qsTr("Edit") }, { "s": "delete", "t": qsTr("Delete") }]
                            delegate: RippleButton {
                                required property var modelData
                                implicitWidth: 26; implicitHeight: 26
                                buttonRadius: Appearance.rounding.full
                                colBackground: "transparent"
                                colBackgroundHover: Appearance.colors.colLayer2Hover
                                onClicked: modelData.s === "edit" ? cv.startEdit(row.noteId, row.text) : cv.store.deleteChat(row.noteId)
                                contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; text: modelData.s; iconSize: Appearance.font.pixelSize.larger; color: Appearance.colors.colSubtext }
                                StyledToolTip { text: modelData.t; visible: parent.hovered }
                            }
                        }
                    }
                }
                StyledText {
                    anchors { right: row.mine ? parent.right : undefined; left: row.mine ? undefined : parent.left }
                    anchors.rightMargin: row.mine ? 6 : 0
                    anchors.leftMargin: row.mine ? 0 : 6
                    text: cv.whenText(row.timestamp)
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colSubtext
                }
            }

            StyledText {   // nothing yet
                visible: list.count === 0 && cv.store.chatSupported && !cv.store.chatApiMissing
                anchors.centerIn: parent
                width: parent.width - 40
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: qsTr("No notes yet. Write one to your phone below, or attach a file.")
                color: Appearance.colors.colSubtext
            }
        }

        // editing banner
        RowLayout {
            visible: cv.editId !== ""
            Layout.fillWidth: true
            MaterialSymbol { text: "edit"; iconSize: Appearance.font.pixelSize.larger; color: Appearance.colors.colPrimary }
            StyledText { Layout.fillWidth: true; text: qsTr("Editing a note · Esc cancels"); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colSubtext }
        }

        // the box
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 42
            radius: 21
            color: Appearance.colors.colLayer2
            border.width: field.activeFocus ? 1 : 0
            border.color: Appearance.colors.colPrimary
            RowLayout {
                anchors { fill: parent; leftMargin: 6; rightMargin: 6 }
                spacing: 2
                RippleButton {
                    implicitWidth: 30; implicitHeight: 30
                    buttonRadius: Appearance.rounding.full
                    colBackground: "transparent"
                    colBackgroundHover: Appearance.colors.colLayer2Hover
                    enabled: cv.store.phoneOnline
                    onClicked: cv.store.chatAttach()
                    contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; text: "attach_file"; iconSize: Appearance.font.pixelSize.larger; color: Appearance.colors.colOnLayer2; opacity: parent.enabled ? 1 : 0.4 }
                    StyledToolTip { text: qsTr("Send files"); visible: parent.hovered }
                }
                StyledTextInput {
                    id: field
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    focus: true
                    maximumLength: 8192
                    onAccepted: cv.sendNow()
                    Keys.onPressed: event => {
                        if ((event.key === Qt.Key_V && (event.modifiers & Qt.ControlModifier)) || (event.key === Qt.Key_Insert && (event.modifiers & Qt.ShiftModifier))) {
                            cv.store.pasteFiles(); event.accepted = true
                        }
                    }
                    StyledText {
                        visible: field.text === ""
                        anchors.verticalCenter: parent.verticalCenter
                        text: cv.store.phoneName !== "" ? qsTr("Note to %1").arg(cv.store.phoneName) : qsTr("Write a note")
                        color: Appearance.colors.colSubtext
                    }
                }
                RippleButton {
                    implicitWidth: 30; implicitHeight: 30
                    buttonRadius: Appearance.rounding.full
                    colBackground: field.text.trim() !== "" ? Appearance.colors.colPrimary : "transparent"
                    colBackgroundHover: Appearance.colors.colPrimaryHover
                    enabled: field.text.trim() !== "" && !cv.store.chatSending
                    onClicked: cv.sendNow()
                    contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; text: cv.editId !== "" ? "check" : "send"; iconSize: Appearance.font.pixelSize.larger; color: field.text.trim() !== "" ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2; opacity: parent.enabled ? 1 : 0.5 }
                    StyledToolTip { text: cv.editId !== "" ? qsTr("Save") : qsTr("Send (Enter)"); visible: parent.hovered }
                }
            }
        }
    }
}
