import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import "nectar"

// Test harness (cage only): the panel in a plain window; IPC "clicks" the real buttons of the real NectarLink components.
ShellRoot {
    FloatingWindow {
        id: win
        visible: true
        implicitWidth: 460; implicitHeight: 860
        color: "#101418"
        PhoneNotifStore { id: st; open: true }
        PhoneNotifPanel { id: pn; anchors.fill: parent; store: st }
        function card(i) { return pn.feedList.itemAtIndex(i) }
        function find(item, pred) {
            if (pred(item)) return item
            for (const c of item.children) { const r = find(c, pred); if (r) return r }
            return null
        }
        function click(root, pred) { const b = find(root, pred); if (!b) return false; b.clicked(); return true }
        IpcHandler {
            target: "t"
            function state(): string {
                return JSON.stringify({ connected: st.connected, count: st.count, feed: st.feed.count, hist: st.history.count, histCount: st.historyCount, undo: st.undoLabel,
                    dark: Theme.dark, seed: Theme.seed, primary: "" + Theme.primary, surface: "" + Theme.surface, card: "" + Theme.cardColor,
                    mode: pn.mode, lightbox: pn.lightbox, appFilter: pn.appFilter, chips: st.appList.map(a => a.name + ":" + a.count),
                    titles: Array.from({ length: st.feed.count }, (_, i) => st.feed.get(i).title + "#" + st.feed.get(i).groupIndex),
                    replying: Array.from({ length: st.feed.count }, (_, i) => win.card(i) ? win.card(i).replying : null) })
            }
            function dbg(i: int): string {
                const c = win.card(i); const fl = win.find(c, it => it.flow !== undefined)
                return JSON.stringify({ h: c.height, ih: c.implicitHeight, w: c.width, flow: fl ? { w: fl.width, h: fl.height, ih: fl.implicitHeight, vis: fl.visible, n: fl.children.length } : null })
            }
            function button(i: int, label: string): bool { return win.click(win.card(i), it => it.text === label && typeof it.clicked === "function") }
            function icon(i: int, labelStart: string): bool { return win.click(win.card(i), it => typeof it.label === "string" && it.label.indexOf(labelStart) === 0 && typeof it.clicked === "function") }
            function replyTo(i: int, text: string): void { win.card(i).replying = true; win.card(i).replyInput.text = text; win.card(i).send() }
            function openReply(i: int): void { win.click(win.card(i), it => it.text === "Reply" && typeof it.clicked === "function") }
            function clearAll(): void { win.click(pn, it => it.symbol === "clear_all" && typeof it.clicked === "function") }
            function undo(): void { win.click(pn, it => it.label === "Undo" && typeof it.clicked === "function") }
            function history(): void { win.click(pn, it => it.symbol === "history" && typeof it.clicked === "function") }
            function search(q: string): void { pn.historySearchInput.text = q }
            function rules(): void { pn.openRules("", "") }
            function chip(label: string): bool { return win.click(pn, it => it.label !== undefined && it.label.indexOf(label) === 0 && typeof it.clicked === "function") }
            function image(i: int): void { pn.lightbox = win.card(i).imageUrl }
            function chat(): void { pn.mode = "chat" }
            function openCard(i: int): void { win.card(i).openAppRequested() }
            function threadState(): string { return JSON.stringify({ mode: pn.mode, title: st.threadTitle, id: st.threadId, err: st.threadError, n: st.thread.count, reply: st.threadReplyAction }) }
            function threadType(text: string): void { pn.threadViewItem.input.text = text }
            function threadSend(): void { pn.threadViewItem.send() }
            function chatState(): string {
                const L = pn.chatViewItem.listView
                return JSON.stringify({ mode: pn.mode, active: st.chatActive, rev: st.chatRev, count: st.chat.count, supported: st.chatSupported, editId: pn.chatViewItem.editId,
                    text: pn.chatViewItem.input.text, atEnd: L.nearEnd, following: L.following, contentH: L.contentHeight, h: L.height,
                    last: st.chat.count > 0 ? st.chat.get(st.chat.count - 1).text : "",
                    notes: Array.from({ length: st.chat.count }, (_, i) => st.chat.get(i).kind + ":" + st.chat.get(i).text.substring(0, 24) + ":" + (st.chat.get(i).incoming ? "in" : "out")) })
            }
            function chatScrollTop(): void { const L = pn.chatViewItem.listView; L.positionViewAtBeginning(); L.evaluate() }
            function chatScrollEnd(): void { const L = pn.chatViewItem.listView; L.positionViewAtEnd(); L.evaluate() }
            function chatType(text: string): void { pn.chatViewItem.input.text = text }
            function chatSend(): void { pn.chatViewItem.sendNow() }
            function chatEditLast(): void { for (let i = st.chat.count - 1; i >= 0; i--) { const r = st.chat.get(i); if (r.kind === "note" && !r.incoming) { pn.chatViewItem.startEdit(r.noteId, r.text); return } } }
            function chatDeleteLast(): void { for (let i = st.chat.count - 1; i >= 0; i--) { const r = st.chat.get(i); if (r.kind === "note" && !r.incoming) { st.deleteChat(r.noteId); return } } }
            function chatEsc(): bool { return pn.chatViewItem.handleEscape() }
            function back(): void { pn.mode = "list"; pn.lightbox = "" }
        }
    }
}
