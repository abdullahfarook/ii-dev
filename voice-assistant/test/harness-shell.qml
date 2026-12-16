import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.bar
import qs.services
import qs.modules.ii.mediaControls

// Test harness (cage only): the real bar Media widget (patched by patch-ii.py) in a mock bar, and the real Settings page below it.
ShellRoot {
    QuickChatTest {}
    FloatingWindow {
        id: win
        visible: true
        implicitWidth: 1000; implicitHeight: 1040
        color: Appearance.m3colors.m3background
        Column {
            anchors.fill: parent
            Rectangle {
                width: parent.width; height: 48; color: Appearance.colors.colLayer0
                Row {
                    anchors.centerIn: parent
                    BarGroup {
                        implicitWidth: 420
                        Media { Layout.fillWidth: true }
                    }
                }
            }
            Rectangle {
                width: parent.width; height: parent.height - 48
                color: Appearance.m3colors.m3surfaceContainerLow
                Loader { id: page; anchors.fill: parent; source: "modules/settings/VoiceAssistantConfig.qml" }
            }
        }
        function find(item, pred) {
            if (pred(item)) return item
            for (const c of item.children) { const r = find(c, pred); if (r) return r }
            return null
        }
        IpcHandler {
            target: "t"
            function state(): string {
                return JSON.stringify({ va: VoiceAssistant.state, connected: VoiceAssistant.connected, shown: VoiceAssistant.pillShown, level: VoiceAssistant.level,
                    meter: VoiceAssistant.meterWanted, pause: VoiceAssistant.pauseWanted, cfg: JSON.stringify(Config.options.voiceAssistant),
                    mics: page.item.mics.length, trained: page.item.trained.length, training: page.item.training, trainMsg: page.item.trainMsg })
            }
            function click(label: string): bool {
                const b = win.find(page.item, it => (it.text === label || it.mainText === label) && typeof it.clicked === "function")
                if (!b) return false
                b.clicked(); return true
            }
            function scroll(y: int): bool {
                const f = win.find(page.item, it => it.contentY !== undefined && it.contentHeight !== undefined)
                if (!f) return false
                f.contentY = y; return true
            }
            function type(text: string): void { win.find(page.item, it => it.placeholderText !== undefined && it.placeholderText.indexOf("Phrase") === 0).text = text }
        }
    }
}
