import QtQuick
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

// Bar button right of the search button (ii-dev/voice-assistant): opens / closes the quick AI chat. Same disc style as the search button.
RippleButton {
    id: root
    implicitWidth: 24
    implicitHeight: 24
    buttonRadius: Appearance.rounding.full
    colBackground: ColorUtils.transparentize(Appearance.colors.colLayer1, 1)
    colBackgroundHover: Appearance.colors.colLayer1Hover
    colRipple: Appearance.colors.colLayer1Active
    onClicked: VoiceAssistant.chatOpen = !VoiceAssistant.chatOpen

    Rectangle {
        anchors.centerIn: parent
        width: 20; height: 20; radius: 10
        antialiasing: true
        color: Appearance.colors.colOnSecondaryContainer
        MaterialSymbol {
            anchors.fill: parent
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: "auto_awesome"      // sparkles: the usual "AI" glyph
            fill: 1
            iconSize: 14
            color: Appearance.colors.colLayer0
        }
    }
}
