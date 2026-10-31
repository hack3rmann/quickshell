import QtQuick
import QtQuick.Layouts
import qs.bar

RowLayout {
    id: root
    spacing: Theme.spacing
    property bool expanded: false
    readonly property bool anyActive: gamma.active || svarov.active || graphics.active

    MouseArea {
        id: anchor
        Layout.preferredWidth: anchorLabel.implicitWidth + Theme.modulePadH * 2
        Layout.preferredHeight: Theme.barHeight
        cursorShape: Qt.PointingHandCursor
        hoverEnabled: true
        onClicked: root.expanded = !root.expanded

        BarText {
            id: anchorLabel
            anchors.centerIn: parent
            text: "󰒓"
            color: root.anyActive ? Theme.text : Theme.muted
            scale: anchor.pressed ? Theme.pressScale : (anchor.containsMouse ? Theme.hoverScale : 1.0)
        }
    }

    RowLayout {
        id: drawer
        spacing: Theme.spacing
        clip: true
        Layout.preferredWidth: root.expanded ? implicitWidth : 0
        opacity: root.expanded ? 1 : 0
        visible: Layout.preferredWidth > 0.5

        Behavior on Layout.preferredWidth {
            NumberAnimation {
                duration: Theme.animDrawer
                easing.type: Easing.OutCubic
            }
        }
        Behavior on opacity {
            NumberAnimation {
                duration: Theme.animNormal
                easing.type: Easing.OutCubic
            }
        }

        GammaDim {
            id: gamma
            onActivated: root.expanded = false
        }
        Vpn {
            id: svarov
            onActivated: root.expanded = false
        }
        Vpn {
            id: graphics
            connectionName: "graphics-vpn"
            glyph: "󰖂"
            onActivated: root.expanded = false
        }
    }
}
