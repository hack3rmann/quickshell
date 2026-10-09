import QtQuick
import qs.bar

Item {
    id: root

    property string thumbUrl: ""
    property bool selected: false
    property bool isRandom: false
    property real skew: 0.32

    // allMonitors: true = plain click / Enter; false = Shift+click / Shift+Enter.
    signal activated(bool allMonitors)

    readonly property real cardW: width
    readonly property real cardH: height
    // Parent shears the clip rect into a parallelogram; child undoes that so the photo stays upright.
    readonly property matrix4x4 skewMatrix: Qt.matrix4x4(1, root.skew, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
    readonly property matrix4x4 unskewMatrix: Qt.matrix4x4(1, -root.skew, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
    readonly property real shearPad: Math.abs(root.skew) * cardH

    transformOrigin: Item.Center
    // Subtle hover grow — stacks with PathView's selected scale on the parent.
    scale: hit.containsMouse ? 1.06 : 1.0

    Behavior on scale {
        NumberAnimation {
            duration: Theme.animFast
            easing.type: Easing.OutCubic
        }
    }

    Item {
        id: skewBox
        anchors.fill: parent
        clip: true
        transform: Matrix4x4 {
            matrix: root.skewMatrix
        }

        // Opaque plate behind the photo (no glass / translucent panelBg).
        Rectangle {
            anchors.fill: parent
            color: "#000000"
        }

        Item {
            // Expand so counter-shear still covers the clipped parallelogram.
            width: root.cardW + root.shearPad * 2
            height: root.cardH
            x: -root.shearPad
            y: 0
            transform: Matrix4x4 {
                matrix: root.unskewMatrix
            }

            Image {
                anchors.fill: parent
                visible: root.thumbUrl.length > 0
                source: root.thumbUrl
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                smooth: true
                opacity: 1
            }

            Rectangle {
                anchors.fill: parent
                visible: root.thumbUrl.length === 0
                color: "#1a1a1a"

                Text {
                    anchors.centerIn: parent
                    text: root.isRandom ? "󰒟" : "󰋩"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pointSize: Theme.fontPointSize * 1.6
                    font.bold: true
                }
            }
        }

        MouseArea {
            id: hit
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            onClicked: mouse => {
                const allMonitors = !(mouse.modifiers & Qt.ShiftModifier);
                root.activated(allMonitors);
            }
        }
    }
}
