import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.bar
import qs.osd

PanelWindow {
    id: root

    readonly property real pillWidth: Math.round(280 * Theme.uiScale / 1.5)
    readonly property real pillPad: Math.round(Theme.menuPad * 1.1)
    readonly property real barHeight: Math.round(8 * Theme.uiScale / 1.5)
    readonly property real bottomMargin: Math.round(36 * Theme.uiScale / 1.5)

    anchors {
        left: true
        right: true
        bottom: true
    }

    margins {
        bottom: root.bottomMargin
    }

    implicitHeight: Math.max(pill.implicitHeight, 1)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    visible: Osd.showing

    property int blurGen: 0
    BackgroundEffect.blurRegion: {
        if (!Osd.showing)
            return null;
        void root.blurGen;
        return blurRegion;
    }

    WlrLayershell.namespace: "quickshell-osd"
    WlrLayershell.layer: WlrLayer.Overlay

    mask: Osd.showing ? pillMask : emptyMask

    Region {
        id: emptyMask
    }

    Region {
        id: pillMask
        item: pill
    }

    Region {
        id: blurRegion
        item: pill
        radius: Theme.radius
    }

    Connections {
        target: Osd
        function onShowingChanged() {
            root.blurGen++;
        }
        function onValueChanged() {
            root.blurGen++;
        }
        function onKindChanged() {
            root.blurGen++;
        }
        function onMutedChanged() {
            root.blurGen++;
        }
    }

    readonly property string iconText: {
        if (Osd.kind === "brightness") {
            if (Osd.value >= 70)
                return "󰃠";
            if (Osd.value >= 40)
                return "󰃟";
            return "󰃞";
        }
        if (Osd.muted || Osd.value <= 0)
            return "󰖁";
        if (Osd.value >= 70)
            return "󰕾";
        if (Osd.value >= 30)
            return "󰖀";
        return "󰕿";
    }

    readonly property real fillFrac: {
        if (Osd.kind === "volume" && Osd.muted)
            return 0;
        return Math.max(0, Math.min(1, Osd.value / 100));
    }

    Rectangle {
        id: pill
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.pillWidth
        implicitHeight: content.implicitHeight + root.pillPad * 2
        radius: Theme.radius
        color: Theme.panelBg
        border.width: Theme.borderWidth
        border.color: Theme.panelBorder
        opacity: Osd.showing ? 1 : 0
        scale: Osd.showing ? 1 : Theme.toastScaleFrom
        transformOrigin: Item.Bottom

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.animToast
                easing.type: Easing.OutBack
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: Theme.animToast
                easing.type: Easing.OutBack
            }
        }

        RowLayout {
            id: content
            anchors {
                fill: parent
                margins: root.pillPad
            }
            spacing: Theme.menuIconGap

            Text {
                text: root.iconText
                color: Theme.text
                font.family: Theme.fontFamily
                font.pointSize: Theme.fontPointSize
                Layout.preferredWidth: Math.round(22 * Theme.uiScale / 1.5)
                horizontalAlignment: Text.AlignHCenter
            }

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: root.barHeight

                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: Theme.selectBg

                    Rectangle {
                        anchors {
                            left: parent.left
                            top: parent.top
                            bottom: parent.bottom
                        }
                        width: parent.width * root.fillFrac
                        radius: parent.radius
                        color: Theme.text
                        opacity: Osd.muted ? 0.35 : 0.9

                        Behavior on width {
                            NumberAnimation {
                                duration: Theme.animFast
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }
            }

            Text {
                text: (Osd.kind === "volume" && Osd.muted) ? "Muted" : (Osd.value + "%")
                color: Theme.text
                font.family: Theme.fontFamily
                font.pointSize: Theme.fontPointSize
                Layout.preferredWidth: Math.round(52 * Theme.uiScale / 1.5)
                horizontalAlignment: Text.AlignRight
            }
        }
    }
}
