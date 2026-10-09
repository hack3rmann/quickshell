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
    readonly property real shearPad: Math.abs(root.skew) * cardH

    // PathView sets scale/opacity on the delegate; keep transform origin centered.
    transformOrigin: Item.Center

    // Parallelogram hit area + visuals (X shear → skewed cards).
    readonly property matrix4x4 skewMatrix: Qt.matrix4x4(1, root.skew, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)

    Item {
        id: skewBox
        anchors.centerIn: parent
        width: root.cardW
        height: root.cardH
        transform: Matrix4x4 {
            matrix: root.skewMatrix
        }

        // Cropped photo (or placeholder).
        Rectangle {
            anchors.fill: parent
            color: Theme.panelBg
            clip: true

            Image {
                anchors.fill: parent
                visible: root.thumbUrl.length > 0
                source: root.thumbUrl
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                smooth: true
            }

            Rectangle {
                anchors.fill: parent
                visible: root.thumbUrl.length === 0
                color: Theme.selectBg

                Text {
                    anchors.centerIn: parent
                    text: root.isRandom ? "󰒟" : "󰋩"
                    color: Theme.muted
                    font.family: Theme.fontFamily
                    font.pointSize: Theme.fontPointSize * 1.6
                    font.bold: true
                }
            }

            // Selected wash.
            Rectangle {
                anchors.fill: parent
                color: Theme.selectBg
                opacity: root.selected ? 1 : 0

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.animFast
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }

        // Border stroke following the (already sheared) rect.
        Rectangle {
            anchors.fill: parent
            color: "transparent"
            border.width: root.selected ? Math.max(2, Theme.borderWidth + 1) : Theme.borderWidth
            border.color: root.selected ? Theme.text : Theme.panelBorder
            opacity: root.selected ? 1 : 0.75

            Behavior on border.color {
                ColorAnimation {
                    duration: Theme.animFast
                    easing.type: Easing.OutCubic
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.clicked()
        }
    }

    // Name under the focused card only (parent sets visible).
    Text {
        id: nameLabel
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: skewBox.bottom
        anchors.topMargin: Math.round(10 * Theme.uiScale / 1.5)
        width: root.cardW * 1.15
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideMiddle
        visible: root.selected && root.label.length > 0
        text: root.label
        color: Theme.muted
        font.family: Theme.fontFamily
        font.pointSize: Theme.fontPointSize * 0.9
        font.bold: true
    }
}
