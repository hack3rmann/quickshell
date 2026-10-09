import QtQuick
import qs.bar

Item {
    id: root

    property string thumbUrl: ""
    property string label: ""
    property bool selected: false
    property bool isRandom: false
    property real skew: 0.32

    signal clicked

    readonly property real cardW: width
    readonly property real cardH: height
    // Parent shears the clip rect into a parallelogram; child undoes that so the photo stays upright.
    readonly property matrix4x4 skewMatrix: Qt.matrix4x4(1, root.skew, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
    readonly property matrix4x4 unskewMatrix: Qt.matrix4x4(1, -root.skew, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
    readonly property real shearPad: Math.abs(root.skew) * cardH

    transformOrigin: Item.Center

    Item {
        id: skewBox
        anchors.centerIn: parent
        width: root.cardW
        height: root.cardH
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
                // Fully opaque samples — no multiply-through.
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

        // Selected ring only — no translucent wash over the photo.
        Rectangle {
            anchors.fill: parent
            color: "transparent"
            border.width: root.selected ? Math.max(2, Theme.borderWidth + 1) : Theme.borderWidth
            border.color: root.selected ? Theme.text : Theme.panelBorder
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.clicked()
        }
    }

    Text {
        id: nameLabel
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.bottom
        anchors.topMargin: Math.round(8 * Theme.uiScale / 1.5)
        width: root.cardW * 1.2
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideMiddle
        visible: root.selected && root.label.length > 0
        text: root.label
        color: Theme.text
        font.family: Theme.fontFamily
        font.pointSize: Theme.fontPointSize * 0.9
        font.bold: true
    }
}
