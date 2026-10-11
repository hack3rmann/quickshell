import QtQuick
import qs.bar

Item {
    id: root

    readonly property int barCount: CavaService.barCount
    readonly property real barWidth: 2.5 * Theme.uiScale
    readonly property real barGap: 1.5 * Theme.uiScale
    readonly property real fullWidth: row.implicitWidth + Theme.modulePadH

    property bool shown: CavaService.active
    property real reveal: shown ? 1 : 0

    Behavior on reveal {
        NumberAnimation {
            duration: Theme.animNormal
            easing.type: Easing.OutCubic
        }
    }

    implicitWidth: fullWidth * reveal
    implicitHeight: Theme.barHeight
    opacity: reveal
    clip: true
    visible: reveal > 0.01

    Row {
        id: row
        anchors.centerIn: parent
        spacing: root.barGap
        height: Theme.barHeight

        Repeater {
            model: root.barCount

            Item {
                required property int index
                width: root.barWidth
                height: Theme.barHeight

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: {
                        const max = CavaService.maxLevel;
                        const level = Math.max(0, Math.min(max, CavaService.levels[index] || 0));
                        return Math.max(1, (level + 1) / (max + 1) * Theme.barHeight);
                    }
                    color: Theme.text
                    radius: 0.5

                    Behavior on height {
                        NumberAnimation {
                            duration: Theme.animCavaBar
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }
        }
    }
}
