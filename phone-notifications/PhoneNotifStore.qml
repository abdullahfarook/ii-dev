import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "nectar"

// Phone notifications (NectarLink): bar button with the notification count + a side panel with everything NectarLink's
// Notifications section does: live feed with groups and Live Updates, reply / actions / Copy code, dismiss, Clear all with
// Undo, history with search, per-app rules. Talks to NectarLink's local API through phone-notifications.sh. Panel behavior
// (open/close, click-away, Esc, monitors) comes from WidgetBase; the panel content only exists while open, the feed
// (a long poll that returns the moment something changes) lives on the button so the badge is always right.

// State and talking to NectarLink for the phone notifications widget (no UI): the live feed (a long poll that returns the
// moment something changes), the phone's status, history, rules and the actions. Used by the bar button and the panel.
Item {
    id: root
    visible: false
    property bool open: false           // the panel is shown (set by the button)
    readonly property string helper: Quickshell.env("PHONE_NOTIF_HELPER") || (Quickshell.env("HOME") + "/.config/hypr/custom/phone-notifications.sh")   // the override is for tests
    property bool connected: false      // NectarLink's API answers
    property bool phoneOnline: false
    property string phoneName: ""
    property int battery: -1
    property bool charging: false
    property string link: ""           // lan | usb | relay | connecting | offline
    property int count: 0
    property string undoLabel: ""
    property bool historyEnabled: true
    property int rev: 0
    property int clock: 0               // ticks every minute while the panel is open (relative times)
    property var online: ({})
    property var rulesApps: []
    property int historyTotal: 0
    property var appList: []            // [{ app, name, count }] of the notifications now in the feed (the filter chips)
    property int historyCount: 0        // dismissed notifications kept (shows the History button)
    property string pendingSheet: ""   // set by the right-click menu: a Sheet the panel opens when it shows ("rules")
    property bool canOpenApp: false     // click a card to open the phone app in a window on this PC (NectarLink's app windows)
    property string historyQuery: ""

    ListModel { id: feedModel }
    ListModel { id: historyModel }
    readonly property alias feed: feedModel
    readonly property alias history: historyModel

    function post(path, obj) {
        optimistic(path, obj || {});
        Quickshell.execDetached([helper, "post", path, JSON.stringify(obj || {})]);
    }
    // what the ported NotificationItem calls (NectarLink's NotificationList API)
    function runAction(deviceId, key, action) { post("action", { "device": deviceId, "key": key, "action": action }); }
    function reply(deviceId, key, action, text) {
        const t = (text || "").trim();
        if (t.length > 0) post("action", { "device": deviceId, "key": key, "action": action, "reply": t });
    }
    function dismiss(deviceId, key) { post("dismiss", { "device": deviceId, "key": key }); }
    function dismissGroup(deviceId, app) { post("dismiss-group", { "device": deviceId, "app": app }); }
    function toggleGroup(app) { post("toggle-group", { "app": app }); }
    function ruleOf(app) { const a = rulesApps.find(x => x.app === app); return a ? a.rule : "show"; }
    // ---- a conversation of a messaging notification, read through NectarLink's own /v1/page (kind "chat") ----
    property bool threadActive: false        // the panel shows the conversation: keep it fresh
    property string threadTitle: ""
    property string threadAppName: ""
    property string threadDevice: ""
    property string threadKey: ""            // the notification it was opened from: replies go through it
    property string threadReplyAction: ""
    property string threadId: ""
    property string threadError: ""
    property bool threadBusy: false
    readonly property alias thread: threadModel
    ListModel { id: threadModel }
    function openThread(deviceId, key, appName, title, replyAction) {
        threadDevice = deviceId; threadKey = key; threadAppName = appName; threadTitle = title; threadReplyAction = replyAction || "";
        threadId = ""; threadError = ""; threadBusy = true; threadModel.clear();
        threadStage("find");
    }
    function threadStage(stage) {
        if (threadProc.running) return;
        threadProc.stage = stage;
        const req = stage === "find"
            ? { "device": threadDevice, "page": "messages", "limit": 96 }
            : { "device": threadDevice, "page": "messages", "thread": threadId, "offset": 0, "limit": 96 };
        threadProc.command = [helper, "page", JSON.stringify(req)];
        threadProc.running = true;
    }
    function threadFail(j) {
        const e = j ? j.error : "offline";
        threadError = e === "not_allowed" ? qsTr("Turn on “Notifications and messages” in NectarLink: Settings > Connection > Local automation API.")
            : e === "chat_unavailable" ? qsTr("This conversation is not available any more.")
            : e === "offline" || e === "unavailable" ? qsTr("The phone is offline.")
            : qsTr("Could not load the conversation.");
    }
    Process {
        id: threadProc
        property string stage: "find"
        stdout: StdioCollector {
            onStreamFinished: {
                let j = null;
                try { j = JSON.parse(text); } catch (e) { j = null; }
                root.threadBusy = false;
                if (!j || !j.ok) { root.threadFail(j); return; }
                root.threadError = "";
                if (threadProc.stage === "find") {
                    // titles carry a changing counter ("Group (8 messages)"): compare them without it, ignoring case
                    const norm = t => (t || "").replace(/\s*\(\d+ (new )?messages?\)\s*$/i, "").trim().toLowerCase();
                    const want = norm(root.threadTitle);
                    let best = null;
                    for (const it of j.items || []) {
                        if (it.kind !== "chat" || (root.threadAppName && it.appName !== root.threadAppName)) continue;
                        const have = norm(it.title);
                        if (have === want && (!best || it.date > best.date)) best = it;
                    }
                    if (!best) { root.threadError = qsTr("This conversation is not in NectarLink’s Messages yet."); return; }
                    root.threadTitle = best.title.replace(/\s*\(\d+ (new )?messages?\)\s*$/i, "");
                    root.threadId = best.id;
                    root.threadStage("read");
                } else {
                    const rows = (j.items || []).slice().sort((a, b) => a.date - b.date);
                    threadModel.clear();
                    let prev = 0;
                    for (const m of rows) {
                        threadModel.append({ "uid": String(m.id), "who": m.title || "", "text": m.subtitle || "", "when": Math.floor(m.date / 1000),
                                             "outgoing": m.outgoing === true, "prev": prev });
                        prev = Math.floor(m.date / 1000);
                    }
                }
            }
        }
    }
    Timer { interval: 4000; repeat: true; running: root.threadActive && root.threadId !== ""; onTriggered: root.threadStage("read") }
    function replyThread(text) {
        const t = (text || "").trim();
        if (t === "" || threadReplyAction === "") return;
        reply(threadDevice, threadKey, threadReplyAction, t);
        threadModel.append({ "uid": "p" + Date.now(), "who": "", "text": t, "when": Math.floor(Date.now() / 1000), "outgoing": true,
                             "prev": threadModel.count > 0 ? threadModel.get(threadModel.count - 1).when : 0 });
        afterReply.restart();
    }
    Timer { id: afterReply; interval: 2500; onTriggered: root.threadStage("read") }

    function openApp(app, name) { post("open-app", { "app": app, "appName": name }); }

    // Rows go at once when dismissed; the next feed (a moment later) confirms or corrects it.
    function removeWhere(test) { for (let i = feedModel.count - 1; i >= 0; i--) if (test(feedModel.get(i))) feedModel.remove(i); }
    function optimistic(path, o) {
        if (path === "dismiss") removeWhere(r => r.key === o.key && !r.ongoing);
        else if (path === "dismiss-group") removeWhere(r => r.app === o.app && !r.ongoing);
        else if (path === "clear") removeWhere(r => !r.ongoing);
    }
    // Quick actions. Mirror screen and Send files open a window: the panel closes so that window gets the focus. Send clipboard
    // and Find phone happen in the background: their result shows as a short notice (and a check on the button).
    signal requestClose()
    property string notice: ""
    property bool noticeOk: true
    property string doneAction: ""
    function quick(cmd) {
        if (cmd === "mirror" || cmd === "send-files") { requestClose(); Quickshell.execDetached([helper, cmd]); return; }
        if (quickProc.running) return;
        quickProc.cmd = cmd;
        quickProc.command = [helper, cmd];
        quickProc.running = true;
    }
    Process {
        id: quickProc
        property string cmd: ""
        stdout: StdioCollector {
            onStreamFinished: {
                let j = null;
                try { j = JSON.parse(text); } catch (e) { j = null; }
                const ok = !!(j && j.ok);
                root.noticeOk = ok;
                root.notice = ok ? (quickProc.cmd === "ring" ? "Ringing your phone" : "Clipboard sent to your phone")
                    : j && j.error === "empty_clipboard" ? "Nothing copied to send"
                    : "Couldn't reach your phone";
                root.doneAction = ok ? quickProc.cmd : "";
                noticeTimer.restart();
            }
        }
    }
    Timer { id: noticeTimer; interval: 2500; onTriggered: { root.notice = ""; root.doneAction = ""; } }
    function copyCode(code) { post("copy-code", { "code": code }); }
    function startNectarLink() { Quickshell.execDetached([helper, "start"]); retry.interval = 1500; retry.restart(); }

    // ---- model sync (keeps delegates, scroll position and half-typed replies when the feed changes) ----
    function flat(it) {
        return {
            "uid": it.deviceId + "\u0001" + it.key, "deviceId": it.deviceId, "key": it.key, "app": it.app, "appName": it.appName,
            "title": it.title, "text": it.text, "sub": it.sub, "when": it.when, "iconUrl": it.iconUrl, "imageUrl": it.imageUrl,
            "actions": JSON.stringify(it.actions || []), "replyAction": it.replyAction, "replyLabel": it.replyLabel,
            "ongoing": it.ongoing, "silent": it.silent === true, "replies": JSON.stringify(it.replies || []), "otpCode": it.otpCode,
            "live": it.live ? JSON.stringify(it.live) : "", "groupCount": it.groupCount, "groupIndex": it.groupIndex,
            "groupExpanded": it.groupExpanded, "groupSummary": it.groupSummary,
            "isChat": !!it.conversation   // a messaging notification: it has a conversation in NectarLink's Messages page
        };
    }
    function syncModel(model, rows, keyOf) {
        for (let i = 0; i < rows.length; i++) {
            const k = keyOf(rows[i]);
            let j = -1;
            for (let n = i; n < model.count; n++) { if (keyOf(model.get(n)) === k) { j = n; break; } }
            if (j < 0) model.insert(i, rows[i]);
            else { if (j !== i) model.move(j, i, 1); model.set(i, rows[i]); }
        }
        if (model.count > rows.length) model.remove(rows.length, model.count - rows.length);
    }

    function applyFeed(j) {
        connected = true;
        rev = j.rev;
        count = j.count;
        undoLabel = j.undoLabel || "";
        historyCount = j.historyCount || 0;
        canOpenApp = j.canOpenApp === true;
        historyEnabled = j.historyEnabled;
        online = j.online || ({});
        phoneOnline = Object.values(online).some(v => v);
        syncModel(feedModel, j.items.map(flat), r => r.uid);
        const seen = {}, list = [];
        for (const it of j.items) {
            if (!seen[it.app]) { seen[it.app] = { "app": it.app, "name": it.appName, "count": 0 }; list.push(seen[it.app]); }
            if (it.groupIndex === 0) seen[it.app].count += it.groupCount;
        }
        appList = list;
    }
    function setOffline() {
        connected = false; phoneOnline = false; count = 0; undoLabel = ""; rev = 0;
        feedModel.clear();
    }

    // ---- the feed: a long poll, so changes show at once without busy polling ----
    property double _polled: 0
    function poll() {
        if (feedProc.running) return;
        _polled = Date.now();
        feedProc.command = [helper, "feed"].concat(rev > 0 ? [String(rev)] : []);
        feedProc.running = true;
    }
    Process {
        id: feedProc
        stdout: StdioCollector {
            onStreamFinished: {
                let j = null;
                try { j = JSON.parse(text); } catch (e) { j = null; }
                if (j && j.ok) {
                    root.applyFeed(j);
                    // never spin: if the answer came back at once with the same revision, wait a little
                    retry.interval = Date.now() - root._polled < 300 ? 1000 : 10;
                } else {
                    root.setOffline();
                    retry.interval = 5000;
                }
                retry.restart();
            }
        }
        onExited: code => { if (code !== 0 && !retry.running) { retry.interval = 5000; retry.restart(); } }
    }
    Timer { id: retry; interval: 10; onTriggered: root.poll() }
    Component.onCompleted: { startupCheck.running = true; poll(); refreshPhone(); }
    Process { id: startupCheck; command: [root.helper, "start"] }   // NectarLink in the tray, no window, if it is not running

    // ---- NectarLink's own theme (settings + wallpaper colors), so the panel looks like the app ----
    function refreshTheme() { if (!themeProc.running) themeProc.running = true; }
    Process {
        id: themeProc
        command: [root.helper, "theme"]
        stdout: StdioCollector {
            onStreamFinished: { try { const j = JSON.parse(text); if (j.ok) Theme.apply(j); } catch (e) {} }
        }
    }
    Timer { interval: 300000; repeat: true; running: root.connected; onTriggered: root.refreshTheme() }
    onConnectedChanged: if (connected) { refreshTheme(); loadRules(); }

    // ---- phone status (battery, link) ----
    function refreshPhone() { if (!devProc.running) devProc.running = true; }
    Process {
        id: devProc
        command: [root.helper, "devices"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    if (j.ok && j.devices.length > 0) {
                        const d = j.devices.find(x => x.online) || j.devices[0];
                        root.phoneName = d.name;
                        root.battery = d.battery ? d.battery.level : -1;
                        root.charging = d.battery ? d.battery.charging : false;
                        root.link = d.link || "";
                    }
                } catch (e) {}
            }
        }
    }
    Timer { interval: 60000; repeat: true; running: root.connected; onTriggered: root.refreshPhone() }


    // ---- the chat with the phone (notes and files): polled only while the panel shows it ----
    property bool chatActive: false     // the Chat view is shown (set by the panel)
    property int chatRev: 0
    property bool chatSupported: true   // the phone's app takes chat notes
    property bool chatHasMore: false
    property bool chatApiMissing: false // NectarLink answers but is a build without /v1/chat
    property bool chatSending: false
    property int chatLimit: 100
    signal chatSendFailed(string text)
    ListModel { id: chatModel }
    readonly property alias chat: chatModel
    function flatChat(it, prev) {
        return { "uid": it.entryId, "kind": it.kind, "noteId": it.noteId, "text": it.text, "incoming": it.incoming, "timestamp": it.timestamp,
                 "prev": prev, "title": it.title, "size": it.size, "thumbUrl": it.thumbUrl, "media": it.media, "mediaUrl": it.mediaUrl,
                 "path": it.path, "canOpen": it.canOpen === true };
    }
    function applyChat(j) {
        chatRev = j.revision;
        chatSupported = j.supported !== false;
        chatHasMore = j.hasMore === true;
        syncModel(chatModel, j.items.map((it, i) => flatChat(it, i > 0 ? j.items[i - 1].timestamp : 0)), r => r.uid);
    }
    function pollChat() {
        if (!chatActive || chatProc.running) return;
        chatProc.polled = Date.now();
        chatProc.command = [helper, "chat", String(chatRev), String(chatLimit)];
        chatProc.running = true;
    }
    Process {
        id: chatProc
        property double polled: 0
        stdout: StdioCollector {
            onStreamFinished: {
                let j = null;
                try { j = JSON.parse(text); } catch (e) { j = null; }
                root.chatApiMissing = !!(j && !j.ok && j.error === "not_found");
                if (j && j.ok) {
                    root.applyChat(j);
                    chatRetry.interval = Date.now() - chatProc.polled < 300 ? 1000 : 10;
                } else {
                    if (!j || j.error === "offline") { chatModel.clear(); root.chatRev = 0; }
                    chatRetry.interval = 5000;
                }
                chatRetry.restart();
            }
        }
        onExited: code => { if (code !== 0 && !chatRetry.running) { chatRetry.interval = 5000; chatRetry.restart(); } }
    }
    Timer { id: chatRetry; interval: 10; onTriggered: root.pollChat() }
    onChatActiveChanged: { if (chatActive) { chatRev = 0; pollChat(); } else chatRetry.stop(); }
    function loadMoreChat() { if (chatHasMore) { chatLimit += 100; chatRev = 0; pollChat(); } }
    function sendChat(text) {
        const t = (text || "").trim();
        if (t.length === 0 || chatSending) return;
        chatSending = true;
        sendProc.sent = t;
        sendProc.command = [helper, "chat-post", "send", JSON.stringify({ "text": t })];
        sendProc.running = true;
    }
    Process {
        id: sendProc
        property string sent: ""
        stdout: StdioCollector {
            onStreamFinished: {
                let j = null;
                try { j = JSON.parse(text); } catch (e) { j = null; }
                root.chatSending = false;
                if (!(j && j.ok)) {
                    root.chatSendFailed(sendProc.sent);
                    root.noticeOk = false;
                    root.notice = j && j.error === "offline" ? "NectarLink is not running" : "The note was not sent";
                    noticeTimer.restart();
                } else { root.chatRev = 0; root.pollChat(); }
            }
        }
    }
    function editChat(noteId, text) { post2("chat-post", "edit", { "noteId": noteId, "text": text }); }
    function deleteChat(noteId) {
        post2("chat-post", "delete", { "noteId": noteId });
        for (let i = chatModel.count - 1; i >= 0; i--) if (chatModel.get(i).noteId === noteId) chatModel.remove(i);
    }
    function post2(cmd, path, obj) { Quickshell.execDetached([helper, cmd, path, JSON.stringify(obj)]); }
    function chatAttach() { if (!attachProc.running) attachProc.running = true; }   // choose files, they go to the phone (the panel stays open)
    Process { id: attachProc; command: [root.helper, "send-files"] }
    // Ctrl+V: files/images in the clipboard go to the phone; nothing like that = pastePlain() (normal text paste)
    signal pastePlain()
    function pasteFiles() { if (!pasteProc.running) pasteProc.running = true; }
    Process {
        id: pasteProc
        command: [root.helper, "paste-files"]
        onExited: code => { if (code === 3) root.pastePlain(); else { root.chatRev = 0; root.pollChat(); } }
    }
    function openFile(path) { if (path) Quickshell.execDetached(["xdg-open", path]); }

    // ---- history and rules (fetched on demand) ----
    function loadHistory(q) {
        historyQuery = q || "";
        histProc.command = [helper, "history", historyQuery];
        histProc.running = true;
    }
    Process {
        id: histProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    if (!j.ok) return;
                    root.historyTotal = j.total;
                    root.syncModel(historyModel, j.items.map(h => ({
                        "uid": h.deviceId + "\u0001" + h.key + "\u0001" + h.removedAt, "deviceId": h.deviceId, "key": h.key, "app": h.app,
                        "appName": h.appName, "title": h.title, "text": h.text, "sub": h.sub, "when": h.when,
                        "removedAt": h.removedAt, "iconUrl": h.iconUrl
                    })), r => r.uid);
                } catch (e) {}
            }
        }
    }
    function loadRules() { rulesProc.running = true; }
    Process {
        id: rulesProc
        command: [root.helper, "rules"]
        stdout: StdioCollector {
            onStreamFinished: { try { const j = JSON.parse(text); if (j.ok) { root.rulesApps = j.apps; root.historyEnabled = j.historyEnabled; root.muteCatchUp(); } } catch (e) {} }
        }
    }
    // ---- mute all (PC only): every app that shows pop-ups is set to "No pop-ups"; the old rules are kept in a file and put back on unmute.
    // The phone itself is untouched. Apps that show up while muted are caught on the next rules load.
    property bool muted: false
    property var mutedSaved: ({})      // app -> rule before the mute
    readonly property string muteFile: Quickshell.env("HOME") + "/.local/state/phone-notifications-mute.json"
    FileView {
        id: muteStore
        path: root.muteFile
        printErrors: false
        onLoaded: { try { const j = JSON.parse(text()); root.mutedSaved = j.apps || ({}); root.muted = j.muted === true; } catch (e) {} }
    }
    function saveMute() { muteStore.setText(JSON.stringify({ "muted": muted, "apps": mutedSaved })); }
    function muteCatchUp() {
        if (!muted) return;
        const saved = Object.assign({}, mutedSaved);
        let changed = false;
        for (const a of rulesApps) if (a.rule === "show") { saved[a.app] = "show"; setRule(a.app, "quiet"); changed = true; }
        if (changed) { mutedSaved = saved; saveMute(); }
    }
    function setMuted(on) {
        if (on === muted) return;
        muted = on;
        if (on) { mutedSaved = ({}); muteCatchUp(); }
        else {
            for (const app in mutedSaved) setRule(app, mutedSaved[app]);
            mutedSaved = ({});
        }
        saveMute();
    }
    onAppListChanged: if (muted) loadRules()
    function setRule(app, rule) {
        post("rules", { "app": app, "rule": rule });
        rulesApps = rulesApps.map(a => a.app === app ? Object.assign({}, a, { "rule": rule }) : a);
    }
    function setHistoryEnabled(on) { post("rules", { "historyEnabled": on }); historyEnabled = on; }


    function onOpened() { clock++; refreshPhone(); poll(); refreshTheme(); loadRules(); }
}
