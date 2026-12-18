import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.modules.common
import qs.modules.common.widgets
import "nectar"

// The panel content in the shell's own style (header with icon and subtitle, icon buttons, search, chips, footer hint; History
// and App rules are views of the panel with a back button). The notification cards are NectarLink's own NotificationItem /
// HistoryItem (nectar/), unchanged, each in the app's card color. `store` is the PhoneNotifStore.
FocusScope {
    id: pn
    required property var store
    signal closeRequested()
    property string mode: "list"           // list | history | rules | chat | thread
    property string appFilter: ""           // "" = all apps, else a package name
    property string rulesApp: ""            // rules view opened from a card's "...": only that app
    property string rulesAppName: ""
    property string lightbox: ""
    // handles for the test harness (cage)
    property alias feedList: feedView
    property alias historyList: histView
    property alias historySearchInput: histField.input
    property alias chatViewItem: chatView
    property alias threadViewItem: threadView

    readonly property bool filtering: appFilter !== ""

    // Clear all: swipe the cards on screen away top to bottom, then clear (the list keeps its room meanwhile)
    property bool clearing: false
    readonly property int swipeMs: 260
    readonly property int swipeStagger: 55
    function swipeDelay(item) { return Math.min(10, Math.max(0, Math.floor((item.y - feedView.contentY) / 120))) * swipeStagger }
    function clearAll() {
        if (clearing) return;
        if (feedView.count === 0) { store.post("clear"); return; }
        clearing = true;
        clearTimer.restart();
    }
    Timer { id: clearTimer; interval: pn.swipeMs + 10 * pn.swipeStagger + 40; onTriggered: { pn.store.post("clear"); pn.clearing = false } }
    function matches(app) { return appFilter === "" || app === appFilter }
    function openRules(app, name) { rulesApp = app || ""; rulesAppName = name || ""; store.loadRules(); mode = "rules" }
    // a messaging card: its whole conversation, here in the panel
    function openChat(deviceId, key, appName, title, replyAction) { store.openThread(deviceId, key, appName, title, replyAction); mode = "thread" }
    function back() { if (lightbox !== "") lightbox = ""; else mode = "list" }
    onModeChanged: { store.chatActive = mode === "chat"; store.threadActive = mode === "thread"; if (mode === "history") store.loadHistory(""); else if (mode === "rules") store.loadRules() }
    Component.onDestruction: store.chatActive = false
    Component.onCompleted: {
        if (store.pendingSheet === "rules") { store.pendingSheet = ""; openRules("", "") }
        keyScope.forceActiveFocus()
    }

    FontLoader { source: "nectar/fonts/Figtree.ttf" }

    component IconBtn: RippleButton {
        id: ib
        property string symbol
        property string tip
        implicitWidth: 30; implicitHeight: 30
        buttonRadius: Appearance.rounding.full
        colBackground: "transparent"
        colBackgroundHover: Appearance.colors.colLayer2Hover
        contentItem: MaterialSymbol {
            horizontalAlignment: Text.AlignHCenter
            text: ib.symbol
            iconSize: Appearance.font.pixelSize.larger
            color: Appearance.colors.colOnLayer2
            opacity: ib.enabled ? 1 : 0.4
        }
        StyledToolTip { text: ib.tip; visible: ib.hovered && ib.tip !== "" }
    }
    component Chip: RippleButton {
        id: chip
        property string label
        property int count: -1               // optional dimmed count after the name
        property bool active: false
        implicitHeight: 28
        implicitWidth: chipRow.implicitWidth + 24
        buttonRadius: Appearance.rounding.full
        colBackground: active ? Appearance.colors.colSecondaryContainer : Appearance.colors.colLayer2
        colBackgroundHover: active ? Appearance.colors.colSecondaryContainerHover : Appearance.colors.colLayer2Hover
        contentItem: Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 6
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.label
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: chip.active ? Font.DemiBold : Font.Normal
                color: chip.active ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer2
            }
            Rectangle {   // count badge
                visible: chip.count >= 0
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(18, badgeText.implicitWidth + 10); height: 18; radius: 9
                color: chip.active ? Qt.rgba(1, 1, 1, 0.18) : Appearance.colors.colLayer1
                StyledText {
                    id: badgeText
                    anchors.centerIn: parent
                    text: chip.count
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: chip.active ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colSubtext
                }
            }
        }
    }
    component Field: Rectangle {
        id: fld
        property alias input: fieldInput
        property string placeholder
        signal edited(string text)
        Layout.fillWidth: true
        implicitHeight: 38
        radius: Appearance.rounding.small
        color: Appearance.colors.colLayer2
        border.width: fieldInput.activeFocus ? 1 : 0
        border.color: Appearance.colors.colPrimary
        MaterialSymbol { id: fieldIcon; anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter } text: "search"; iconSize: Appearance.font.pixelSize.larger; color: Appearance.colors.colSubtext }
        StyledTextInput {
            id: fieldInput
            anchors { left: fieldIcon.right; right: parent.right; top: parent.top; bottom: parent.bottom; leftMargin: 8; rightMargin: 12 }
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            onTextChanged: fld.edited(text)
            StyledText { visible: fieldInput.text === ""; anchors.verticalCenter: parent.verticalCenter; text: fld.placeholder; color: Appearance.colors.colSubtext }
        }
    }
    FocusScope {
        id: keyScope
        anchors.fill: parent
        // Esc: the picture, then a view back to the list, then the search, then (falls through to WidgetBase) the panel
        Keys.onEscapePressed: event => {
            if (pn.lightbox !== "") pn.lightbox = ""
            else if (pn.mode === "chat" && chatView.handleEscape()) {}
            else if (pn.mode !== "list") pn.mode = "list"
            else if (pn.appFilter !== "") pn.appFilter = ""
            else event.accepted = false
        }

        ColumnLayout {
            anchors { fill: parent; margins: 12 }
            spacing: 8

            // ---- header ----
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                IconBtn { visible: pn.mode !== "list"; symbol: "arrow_back"; tip: qsTr("Back (Esc)"); onClicked: pn.mode = "list" }
                Item {  // a tall, narrow phone with the battery ring and percentage in the middle; as tall as the two rows of text
                    id: phoneGlyph
                    visible: pn.mode === "list"
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 58
                    readonly property int b: (pn.store.phoneOnline ? pn.store.battery : -1)
                    Rectangle {  // the body
                        anchors.fill: parent
                        radius: 8
                        color: "transparent"
                        border.width: 1.5
                        border.color: Appearance.colors.colOnSecondaryContainer
                        opacity: pn.store.phoneOnline ? 1 : 0.5
                        Rectangle { anchors { bottom: parent.bottom; bottomMargin: 3; horizontalCenter: parent.horizontalCenter } width: 10; height: 2; radius: 1; color: Appearance.colors.colOnSecondaryContainer; opacity: 0.8 }
                    }
                    CircularProgress {  // the battery level as a ring around the percentage
                        visible: phoneGlyph.b >= 0
                        anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: -2 }
                        implicitSize: 24
                        lineWidth: 2
                        value: Math.max(0, Math.min(100, phoneGlyph.b)) / 100
                        colPrimary: pn.store.charging ? "#43a047" : phoneGlyph.b < 20 ? "#ef5350" : Appearance.colors.colOnSecondaryContainer
                        colSecondary: Qt.rgba(1, 1, 1, 0.12)
                        enableAnimation: false
                        // mirrored so the fill ends at 12 o'clock and drains clockwise; the text is mirrored back
                        transform: Scale { origin.x: 12; xScale: -1 }
                        StyledText {
                            id: pctText
                            anchors.centerIn: parent
                            transform: Scale { origin.x: pctText.width / 2; xScale: -1 }
                            text: phoneGlyph.b
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnSecondaryContainer
                        }
                    }
                    MaterialSymbol { visible: phoneGlyph.b < 0; anchors.centerIn: parent; text: pn.store.phoneOnline ? "smartphone" : "wifi_off"; iconSize: Appearance.font.pixelSize.larger; color: Appearance.colors.colOnSecondaryContainer }
                    StyledToolTip { text: phoneGlyph.b >= 0 ? (pn.store.charging ? qsTr("Battery %1%, charging").arg(phoneGlyph.b) : qsTr("Battery %1%").arg(phoneGlyph.b)) : qsTr("Phone"); visible: glyphHover.hovered }
                    HoverHandler { id: glyphHover }
                }
                ColumnLayout {
                    id: headerText
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 3
                    StyledText {
                        Layout.fillWidth: true
                        text: pn.mode === "thread" ? pn.store.threadTitle
                            : pn.mode === "chat" ? qsTr("Chat")
                            : pn.mode === "history" ? qsTr("Notification history")
                            : pn.mode === "rules" ? (pn.rulesApp !== "" ? qsTr("%1 notifications").arg(pn.rulesAppName) : qsTr("App rules"))
                            : pn.store.phoneName !== "" ? pn.store.phoneName : qsTr("Phone notifications")
                        font.pixelSize: Appearance.font.pixelSize.larger
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        color: Appearance.colors.colOnLayer2
                    }
                    StyledText {
                        visible: pn.mode !== "list"
                        Layout.fillWidth: true
                        text: pn.mode === "thread" ? pn.store.threadAppName
                            : pn.mode === "chat" ? (pn.store.phoneName !== "" ? qsTr("With %1").arg(pn.store.phoneName) : "")
                            : pn.mode === "history" ? (pn.store.historyTotal > 0 ? qsTr("Dismissed in the last 24 hours") : qsTr("No recent notifications"))
                            : pn.mode === "rules" ? qsTr("What each app's notifications do on this PC")
                            : ""
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                        elide: Text.ElideRight
                    }
                    RowLayout {  // under the name: status only (connection and link), small and quiet like a subtitle
                        visible: pn.mode === "list"
                        Layout.fillWidth: true
                        spacing: 4
                        MaterialSymbol {
                            visible: pn.store.connected
                            text: pn.store.phoneOnline ? "check_circle" : "link_off"
                            fill: 1
                            iconSize: Appearance.font.pixelSize.normal
                            color: pn.store.phoneOnline ? "#43a047" : Appearance.colors.colSubtext
                        }
                        StyledText {
                            text: !pn.store.connected ? qsTr("NectarLink is not running") : pn.store.phoneOnline ? qsTr("Connected") : qsTr("Offline")
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                        StyledText { visible: linkIcon.visible; text: "·"; font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colSubtext }
                        MaterialSymbol {
                            id: linkIcon
                            visible: pn.store.phoneOnline && pn.store.link !== ""
                            text: pn.store.link === "usb" ? "usb" : pn.store.link === "relay" ? "cloud" : "wifi"
                            iconSize: Appearance.font.pixelSize.normal
                            color: Appearance.colors.colSubtext
                        }
                        StyledText {
                            visible: linkIcon.visible
                            Layout.fillWidth: true
                            text: pn.store.link === "usb" ? qsTr("USB") : pn.store.link === "relay" ? qsTr("Relay") : qsTr("Wi-Fi")
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                            elide: Text.ElideRight
                        }
                        Item { visible: !linkIcon.visible; Layout.fillWidth: true }
                    }
                }
                IconBtn { id: clearHistBtn; visible: pn.mode === "history" && pn.store.historyTotal > 0; symbol: "delete"; tip: qsTr("Clear history"); onClicked: pn.store.post("history/clear") }
            }

            // ---- list: search, app chips, the feed ----
            // ---- toolbar: what to do with the phone (left), the panel's own views (right) ----
            RowLayout {
                visible: pn.mode === "list" && pn.store.connected
                Layout.fillWidth: true
                spacing: 2
                IconBtn { symbol: "screen_share"; tip: qsTr("Mirror screen"); enabled: pn.store.phoneOnline; onClicked: pn.store.quick("mirror") }
                IconBtn { symbol: "chat"; tip: qsTr("Chat with the phone"); onClicked: pn.mode = "chat" }
                IconBtn { symbol: "send"; tip: qsTr("Send files"); enabled: pn.store.phoneOnline; onClicked: pn.store.quick("send-files") }
                IconBtn { symbol: pn.store.doneAction === "send-clipboard" ? "check" : "content_paste_go"; tip: qsTr("Send clipboard"); enabled: pn.store.phoneOnline; onClicked: pn.store.quick("send-clipboard") }
                IconBtn { symbol: pn.store.doneAction === "ring" ? "check" : "notifications_active"; tip: qsTr("Find phone"); enabled: pn.store.phoneOnline; onClicked: pn.store.quick("ring") }
                Item { Layout.fillWidth: true }
                IconBtn { visible: pn.store.historyEnabled && pn.store.historyCount > 0; symbol: "history"; tip: qsTr("Notification history (last 24 hours)"); onClicked: pn.mode = "history" }
                IconBtn { symbol: pn.store.muted ? "notifications_off" : "notifications"; tip: pn.store.muted ? qsTr("Muted on this PC (click to unmute)") : qsTr("Mute all phone notifications on this PC"); onClicked: pn.store.setMuted(!pn.store.muted) }
                IconBtn { symbol: "tune"; tip: qsTr("App rules"); onClicked: pn.openRules("", "") }
                IconBtn { symbol: "open_in_new"; tip: qsTr("Open NectarLink"); onClicked: { Quickshell.execDetached([pn.store.helper, "open"]); pn.closeRequested() } }
            }
            Rectangle { visible: pn.mode === "list" && pn.store.connected; Layout.fillWidth: true; implicitHeight: 1; color: Appearance.colors.colOutlineVariant }
            RowLayout {
                visible: pn.mode === "list" && pn.store.connected
                opacity: pn.store.count > 0 ? 1 : 0
                enabled: pn.store.count > 0
                Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                Layout.fillWidth: true
                spacing: 4
            Flickable {   // one scrollable row (wheel or drag) instead of a tall wrapped block
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                implicitHeight: 28
                contentWidth: chipsRow.implicitWidth
                contentHeight: 28
                flickableDirection: Flickable.HorizontalFlick
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: (e) => parent.contentX = Math.max(0, Math.min(parent.contentWidth - parent.width, parent.contentX - (e.angleDelta.y + e.angleDelta.x) / 2))
                }
                Row {
                    id: chipsRow
                    spacing: 6
                    Chip { label: qsTr("All"); count: pn.store.count; active: pn.appFilter === ""; onClicked: pn.appFilter = "" }
                    Repeater {
                        model: pn.store.appList
                        delegate: Chip {
                            required property var modelData
                            label: modelData.name
                            count: modelData.count
                            active: pn.appFilter === modelData.app
                            onClicked: pn.appFilter = pn.appFilter === modelData.app ? "" : modelData.app
                        }
                    }
                }
            }
                IconBtn { id: clearAllBtn; Layout.alignment: Qt.AlignTop; symbol: "clear_all"; tip: qsTr("Clear all"); onClicked: pn.clearAll() }
            }
            StyledListView {
                id: feedView
                visible: pn.mode === "list"
                animateAppearance: false
                // StyledListView's transitions are empty when animateAppearance is false; an empty remove
                // transition leaves removed delegates painted (collapsed group cards overlapped the next card)
                // Removals (single dismiss, group clear, Clear all) fade and slide out, then the rest glide up. Each animation ends
                // with the delegate gone (opacity 0), so nothing stays painted.
                add: null; addDisplaced: null; move: null; moveDisplaced: null
                remove: Transition { ParallelAnimation {
                    NumberAnimation { property: "opacity"; to: 0; duration: 220; easing.type: Easing.InCubic }
                    NumberAnimation { property: "x"; to: feedView.width * 0.25; duration: 220; easing.type: Easing.InCubic }
                } }
                // No displaced transitions: a feed update (insert/move) landing mid-animation left cards stuck at stale y
                // positions, stacked on top of each other. Cards snap to their place instead.
                removeDisplaced: null; displaced: null
                Layout.fillWidth: true
                Layout.fillHeight: pn.clearing || !(count === 0 || (pn.filtering && contentHeight < 1))   // empty: give all the room to the centred empty state
                clip: true
                spacing: 0
                model: pn.store.feed
                boundsBehavior: Flickable.StopAtBounds
                // the app's own NotificationItem is the delegate (its roles are filled from the model), on the panel's own background
                delegate: NotificationItem {
                    id: ni
                    readonly property bool shown: pn.matches(app)
                    width: feedView.width
                    visible: shown
                    height: shown ? implicitHeight + 4 : 0
                    list: pn.store
                    clock: pn.store.clock
                    required property bool isChat
                    // a messaging card opens its conversation in NectarLink; other cards keep opening the phone app window (if it works)
                    canOpenApp: (isChat || pn.store.canOpenApp) && app.length > 0
                    onOpenAppRequested: isChat ? pn.openChat(deviceId, key, appName, title, replyAction) : pn.store.openApp(app, appName.length > 0 ? appName : app)
                    onOptionsRequested: pn.openRules(app, appName)
                    onImageClicked: url => pn.lightbox = url
                    // Clear all: cards swipe off to the right one after another, like Android
                    transform: Translate { id: sw }
                    SequentialAnimation {
                        id: swipeOut
                        PauseAnimation { duration: pn.swipeDelay(ni) }
                        ParallelAnimation {
                            NumberAnimation { target: sw; property: "x"; to: feedView.width; duration: pn.swipeMs; easing.type: Easing.InCubic }
                            NumberAnimation { target: ni; property: "opacity"; to: 0; duration: pn.swipeMs; easing.type: Easing.InCubic }
                        }
                    }
                    Connections {
                        target: pn
                        function onClearingChanged() {
                            if (pn.clearing && ni.shown && !ongoing) swipeOut.start();
                            else if (!pn.clearing && (swipeOut.running || sw.x !== 0)) unswipe.restart();
                        }
                    }
                    // a card that was swiped but not removed (ongoing, or the clear failed) comes back; removed ones are gone by then
                    Timer { id: unswipe; interval: 1000; onTriggered: { swipeOut.stop(); sw.x = 0; ni.opacity = 1 } }
                }
                // Wheel scrolling done here, above the cards: a card's own inner Flickable (action buttons) or the delayed
                // StyledListView wheel area could swallow the wheel, so the feed never scrolled. NoButton: clicks pass through.
                MouseArea {
                    anchors.fill: parent
                    z: 100
                    acceptedButtons: Qt.NoButton
                    onWheel: wheel => {
                        const max = Math.max(0, feedView.contentHeight - feedView.height)
                        feedView.contentY = Math.max(0, Math.min(max, feedView.contentY - wheel.angleDelta.y * 0.8))
                        wheel.accepted = true
                    }
                }
            }
            // empty states
            Item {
                id: emptyState
                readonly property bool want: pn.mode === "list" && !pn.clearing && (feedView.count === 0 || (pn.filtering && feedView.contentHeight < 1))
                visible: want
                opacity: 0
                onWantChanged: if (want) fadeIn.restart(); else opacity = 0
                NumberAnimation { id: fadeIn; target: emptyState; property: "opacity"; from: 0; to: 1; duration: 320; easing.type: Easing.OutCubic }
                Layout.fillWidth: true; Layout.fillHeight: true
                ColumnLayout {
                    anchors.centerIn: parent
                    width: Math.min(parent.width - 32, 420)
                    spacing: 10
                    MaterialSymbol { Layout.alignment: Qt.AlignHCenter; text: !pn.store.connected ? "phonelink_off" : !pn.store.phoneOnline ? "phonelink_off" : "notifications_off"; iconSize: 48; color: Appearance.colors.colSubtext }
                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: !pn.store.connected ? qsTr("NectarLink is not running")
                            : !pn.store.phoneOnline ? qsTr("Phone not connected")
                            : pn.filtering && feedView.count > 0 ? qsTr("Nothing matches")
                            : qsTr("No notifications")
                        font.pixelSize: Appearance.font.pixelSize.larger
                        font.weight: Font.Medium
                        color: Appearance.colors.colOnLayer2
                    }
                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        text: !pn.store.connected ? qsTr("The NectarLink app isn't reachable, so phone notifications can't be shown.")
                            : !pn.store.phoneOnline ? qsTr("Connect your phone to see its notifications here.")
                            : pn.filtering && feedView.count > 0 ? qsTr("Try a different search.")
                            : qsTr("New notifications from your phone will appear here.")
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colSubtext
                    }
                    RippleButton {
                        visible: !pn.store.connected
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: 6
                        implicitWidth: 160; implicitHeight: 40
                        buttonRadius: Appearance.rounding.full
                        colBackground: Appearance.colors.colPrimary
                        colBackgroundHover: Appearance.colors.colPrimaryHover
                        onClicked: pn.store.startNectarLink()
                        contentItem: RowLayout {
                            spacing: 6
                            Item { Layout.fillWidth: true }
                            MaterialSymbol { text: "play_arrow"; iconSize: Appearance.font.pixelSize.larger; color: Appearance.colors.colOnPrimary }
                            StyledText { text: qsTr("Start NectarLink"); color: Appearance.colors.colOnPrimary }
                            Item { Layout.fillWidth: true }
                        }
                    }
                }
            }

            // ---- a conversation from a card ----
            PhoneThreadView {
                id: threadView
                visible: pn.mode === "thread"
                Layout.fillWidth: true
                Layout.fillHeight: true
                store: pn.store
            }

            // ---- chat ----
            PhoneChatView {
                id: chatView
                visible: pn.mode === "chat"
                Layout.fillWidth: true
                Layout.fillHeight: true
                store: pn.store
                onOpenPicture: url => pn.lightbox = url
            }

            // ---- history ----
            Field {
                id: histField
                visible: pn.mode === "history" && pn.store.historyTotal > 0
                placeholder: qsTr("Search notification history")
                onEdited: text => histDebounce.restart()
                Timer { id: histDebounce; interval: 200; onTriggered: pn.store.loadHistory(histField.input.text.trim()) }
            }
            StyledListView {
                id: histView
                visible: pn.mode === "history"
                animateAppearance: false
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 0
                model: pn.store.history
                boundsBehavior: Flickable.StopAtBounds
                delegate: HistoryItem {
                    id: hi
                    required property string deviceId
                    required property string app
                    width: histView.width
                    height: implicitHeight + 4
                    canOpenApp: pn.store.canOpenApp && app.length > 0
                    onOpenAppRequested: pn.store.openApp(app, appName.length > 0 ? appName : app)
                }
            }

            // ---- app rules ----
            StyledListView {
                id: rulesView
                visible: pn.mode === "rules"
                animateAppearance: false
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 4
                boundsBehavior: Flickable.StopAtBounds
                model: pn.rulesApp !== "" ? pn.store.rulesApps.filter(a => a.app === pn.rulesApp) : pn.store.rulesApps
                delegate: Rectangle {
                    id: ruleRow
                    required property var modelData
                    width: rulesView.width
                    implicitHeight: 48
                    radius: Appearance.rounding.small
                    color: Appearance.colors.colLayer2
                    RowLayout {
                        anchors { fill: parent; leftMargin: 10; rightMargin: 8 }
                        spacing: 8
                        Item {
                            implicitWidth: 28; implicitHeight: 28
                            Image { id: ric; anchors.fill: parent; source: ruleRow.modelData.icon; sourceSize: Qt.size(56, 56); asynchronous: true; visible: status === Image.Ready }
                            Avatar { anchors.fill: parent; name: ruleRow.modelData.name; visible: ric.status !== Image.Ready }
                        }
                        StyledText { Layout.fillWidth: true; text: ruleRow.modelData.name; elide: Text.ElideRight; color: Appearance.colors.colOnLayer2 }
                        Repeater {
                            model: [{ "k": "show", "t": qsTr("Show") }, { "k": "quiet", "t": qsTr("No pop-ups") }, { "k": "hidden", "t": qsTr("Hide") }]
                            delegate: Chip {
                                required property var modelData
                                label: modelData.t
                                active: ruleRow.modelData.rule === modelData.k
                                onClicked: pn.store.setRule(ruleRow.modelData.app, modelData.k)
                            }
                        }
                    }
                }
            }

            // ---- footer hint ----
            StyledText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: pn.mode === "list" ? qsTr("Reply, act and dismiss right here · Esc closes")
                    : pn.mode === "thread" ? qsTr("Enter sends the reply · Esc goes back")
                    : pn.mode === "chat" ? qsTr("Enter sends · Esc goes back")
                    : pn.mode === "history" ? qsTr("Esc goes back")
                    : qsTr("Esc goes back")
                font.pixelSize: Appearance.font.pixelSize.smallest
                color: Appearance.colors.colSubtext
            }
        }

        // ---- Undo snackbar after a dismiss or Clear all: floats over the bottom, slides up, never moves the layout ----
        Rectangle {
            id: undoBar
            readonly property bool shown: pn.mode === "list" && pn.store.undoLabel.length > 0
            property string lastLabel: ""
            onShownChanged: if (shown) { lastLabel = pn.store.undoLabel; undoTimer.restart() } else undoTimer.stop()
            z: 50
            visible: opacity > 0.01
            opacity: shown ? 1 : 0
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 16 }
            anchors.bottomMargin: shown ? 40 : 16
            implicitHeight: 44
            radius: 22
            color: Appearance.m3colors.m3inverseSurface
            Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            Behavior on anchors.bottomMargin { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
            // goes away by itself after 5 s (paused while hovered), then the server forgets the undo
            Timer { id: undoTimer; interval: 5000; onTriggered: { pn.store.undoLabel = ""; pn.store.post("undo/clear") } }
            Connections { target: pn.store; function onUndoLabelChanged() { if (pn.store.undoLabel.length > 0) { undoBar.lastLabel = pn.store.undoLabel; undoTimer.restart() } } }
            HoverHandler { onHoveredChanged: if (hovered) undoTimer.stop(); else if (undoBar.shown) undoTimer.restart() }
            RowLayout {
                anchors { fill: parent; leftMargin: 18; rightMargin: 6 }
                spacing: 4
                StyledText { Layout.fillWidth: true; text: pn.store.undoLabel.length > 0 ? pn.store.undoLabel : undoBar.lastLabel; elide: Text.ElideRight; color: Appearance.m3colors.m3inverseOnSurface }
                RippleButton {
                    implicitWidth: undoTxt.implicitWidth + 24; implicitHeight: 32
                    buttonRadius: Appearance.rounding.full
                    colBackground: "transparent"
                    colBackgroundHover: Qt.rgba(1, 1, 1, 0.08)
                    onClicked: pn.store.post("undo")
                    contentItem: StyledText { id: undoTxt; text: qsTr("Undo"); horizontalAlignment: Text.AlignHCenter; font.weight: Font.Medium; color: Appearance.m3colors.m3inversePrimary }
                }
                RippleButton {
                    implicitWidth: 32; implicitHeight: 32
                    buttonRadius: Appearance.rounding.full
                    colBackground: "transparent"
                    colBackgroundHover: Qt.rgba(1, 1, 1, 0.08)
                    onClicked: { pn.store.undoLabel = ""; pn.store.post("undo/clear") }
                    contentItem: MaterialSymbol { text: "close"; iconSize: 18; horizontalAlignment: Text.AlignHCenter; color: Appearance.m3colors.m3inverseOnSurface }
                }
            }
        }

        // ---- short notice after Send clipboard / Find phone ----
        Rectangle {
            visible: opacity > 0
            opacity: pn.store.notice !== "" ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 150 } }
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 40 }
            implicitWidth: noticeRow.implicitWidth + 28; implicitHeight: 38
            radius: 19
            color: Appearance.m3colors.m3inverseSurface
            RowLayout {
                id: noticeRow
                anchors.centerIn: parent
                spacing: 8
                MaterialSymbol {
                    text: pn.store.noticeOk ? "check_circle" : "error"
                    fill: 1
                    iconSize: Appearance.font.pixelSize.larger
                    color: pn.store.noticeOk ? "#43a047" : "#ef5350"
                }
                StyledText { text: pn.store.notice; color: Appearance.m3colors.m3inverseOnSurface }
            }
        }

        // ---- picture preview (click or Esc closes) ----
        Rectangle {
            visible: pn.lightbox !== ""
            anchors.fill: parent
            color: "#cc000000"
            radius: Appearance.rounding.normal
            MouseArea { anchors.fill: parent; onClicked: pn.lightbox = "" }
            Image { anchors { fill: parent; margins: 16 } source: pn.lightbox; fillMode: Image.PreserveAspectFit; asynchronous: true; smooth: true; mipmap: true }
        }
    }
}
