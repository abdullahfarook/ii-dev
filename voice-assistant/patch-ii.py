#!/usr/bin/env python3
"""Patches ii for the voice assistant (idempotent): installs VoiceAssistant.qml / VoicePill.qml / VoiceAssistantConfig.qml
and adds the config object, the Settings page and the pill to upstream files.
  patch-ii.py [QS_DIR]      QS_DIR defaults to ~/.config/quickshell/ii (tests pass a copy)"""
import os, shutil, sys

HERE = os.path.dirname(os.path.abspath(__file__))
Q = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/.config/quickshell/ii")

CONFIG_BLOCK = '''            property JsonObject voiceAssistant: JsonObject { // ii-dev/voice-assistant, edited in Settings -> Voice
                property bool enabled: true
                property string wakeWord: "hey_jarvis" // hey_jarvis, alexa, hey_mycroft, timer, weather, or custom:<name>
                property int threshold: 50
                property string micSource: ""
                property bool showWidget: true
                property bool chatOnVoice: true
                property bool notifyAnswer: true
                property bool speak: true
                property int volume: 100
                property string claudeModel: "haiku"
                property string whisperModel: "base.en"
                property int endSilenceMs: 1000
                property int answerSeconds: 8
                property string extraPrompt: ""
            }
'''
PAGE_BLOCK = '''        {
            name: Translation.tr("Voice"),
            icon: "mic",
            component: "modules/settings/VoiceAssistantConfig.qml"
        },
'''


def edit(rel, marker, anchor, new, before=True):
    p = os.path.join(Q, rel)
    s = open(p).read()
    if marker in s:
        print(f"{rel}: already patched"); return
    if s.count(anchor) != 1:
        sys.exit(f"{rel}: anchor not found exactly once ({s.count(anchor)}): {anchor[:50]!r}")
    s = s.replace(anchor, new + anchor if before else anchor + new)
    open(p, "w").write(s); print(f"{rel}: patched")


for src, dst in (("VoiceAssistant.qml", "services/VoiceAssistant.qml"), ("VoicePill.qml", "modules/ii/bar/VoicePill.qml"),
                 ("VoiceAssistantConfig.qml", "modules/settings/VoiceAssistantConfig.qml"),
                 ("QuickChat.qml", "modules/ii/mediaControls/QuickChat.qml"),
                 ("AssistantButton.qml", "modules/ii/bar/AssistantButton.qml")):
    shutil.copy(os.path.join(HERE, "qml", src), os.path.join(Q, dst)); print(f"{dst}: installed")

edit("modules/common/Config.qml", "property JsonObject voiceAssistant", "            property JsonObject appearance: JsonObject {", CONFIG_BLOCK)
edit("settings.qml", "VoiceAssistantConfig.qml", '''        {
            name: Translation.tr("Advanced"),''', PAGE_BLOCK)
edit("modules/ii/bar/Media.qml", "voicePill", "    RowLayout { // Real content\n        id: rowLayout\n",
     "    VoicePill { // ii-dev/voice-assistant: replaces the media text while the assistant listens / answers\n        id: voicePill\n        anchors.fill: parent\n        z: 10\n    }\n\n")
edit("modules/ii/bar/Media.qml", "opacity: voicePill.shown", "        id: rowLayout\n",
     "        opacity: voicePill.shown ? 0 : 1\n        Behavior on opacity { NumberAnimation { duration: 220 } }\n", before=False)
edit("panelFamilies/IllogicalImpulseFamily.qml", "QuickChat", "    PanelLoader { component: NotificationPopup {} }\n", "    PanelLoader { component: QuickChat {} } // ii-dev/voice-assistant\n")
edit("modules/common/Config.qml", "property bool chatOnVoice", "                property bool notifyAnswer: true\n", "                property bool chatOnVoice: true\n")
edit("modules/ii/bar/BarContent.qml", "AssistantButton", "            SearchButton { // search / launcher button\n                Layout.alignment: Qt.AlignVCenter\n            }\n",
     "            AssistantButton { // ii-dev/voice-assistant: quick AI chat, right of the search button\n                Layout.alignment: Qt.AlignVCenter\n            }\n", before=False)
