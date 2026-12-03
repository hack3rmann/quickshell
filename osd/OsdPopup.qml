import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.bar
import qs.osd

PanelWindow {
    id: root

    readonly property bool hovered: root.visible && pillHover.hovered
    readonly property real basePillWidth: Math.round(280 * Theme.uiScale / 1.5)
    // Grow to the right when boost scale unlocks so the 100% point stays put under the cursor.
    readonly property real pillWidth: root.basePillWidth * (Osd.kind === "volume" && Osd.volumeExpanded ? 1.5 : 1)
    readonly property real pillPad: Math.round(Theme.menuPad * 1.1)
    readonly property real barHeight: Math.round(10 * Theme.uiScale / 1.5)
    readonly property real bottomMargin: Math.round(36 * Theme.uiScale / 1.5)
    readonly property real trackMax: (Osd.kind === "volume" && Osd.volumeExpanded) ? Osd.volumeMax : 100
    readonly property bool overHundred: Osd.kind === "volume" && !Osd.muted && Osd.value > 100
    readonly property real fillFrac: {
        if (Osd.kind === "volume" && Osd.muted)
            return 0;
        return Math.max(0, Math.min(1, Osd.value / root.trackMax));
    }
    readonly property real hundredFrac: (Osd.kind === "volume" && Osd.volumeExpanded) ? (100 / Osd.volumeMax) : -1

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
        function onVolumeExpandedChanged() {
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

    function levelFromX(x, width) {
        if (width <= 0)
            return 0;
        const frac = Math.max(0, Math.min(1, x / width));
        return Math.round(frac * root.trackMax);
    }

    function applyAt(x, width) {
        if (Osd.kind === "brightness") {
            Osd.applyBrightness(root.levelFromX(x, width));
            return;
        }

        if (!Osd.volumeExpanded) {
            const level = root.levelFromX(x, width);
            Osd.applyVolume(level);
            // Unlock 1.5× boost scale once the drag reaches the right edge.
            if (width > 0 && x / width >= 0.98)
                Osd.expandVolumeScale();
            return;
        }

        Osd.applyVolume(root.levelFromX(x, width));
    }

    Rectangle {
        id: pill
        // Left edge stays at the unscaled centered position so growth extends rightward.
        x: parent.width / 2 - root.basePillWidth / 2
        width: root.pillWidth
        implicitHeight: content.implicitHeight + root.pillPad * 2
        radius: Theme.radius
        color: Theme.panelBg
        border.width: Theme.borderWidth
        border.color: Theme.panelBorder
        opacity: Osd.showing ? 1 : 0
        scale: Osd.showing ? 1 : Theme.toastScaleFrom
        transformOrigin: Item.Bottom

        HoverHandler {
            id: pillHover
        }

        Behavior on width {
            NumberAnimation {
                duration: Theme.animFast
                easing.type: Easing.OutCubic
            }
        }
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
                color: root.overHundred ? Theme.urgent : Theme.text
                font.family: Theme.fontFamily
                font.pointSize: Theme.fontPointSize
                Layout.preferredWidth: Math.round(22 * Theme.uiScale / 1.5)
                horizontalAlignment: Text.AlignHCenter
            }

            Item {
                id: trackSlot
                Layout.fillWidth: true
                Layout.preferredHeight: Math.max(root.barHeight, Math.round(22 * Theme.uiScale / 1.5))

                Rectangle {
                    id: track
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: root.barHeight
                    radius: height / 2
                    color: Theme.selectBg

                    Rectangle {
                        id: fill
                        anchors {
                            left: parent.left
                            top: parent.top
                            bottom: parent.bottom
                        }
                        width: parent.width * root.fillFrac
                        radius: parent.radius
                        color: root.overHundred ? Theme.urgent : Theme.text
                        opacity: Osd.muted ? 0.35 : 0.9

                        Behavior on width {
                            enabled: !Osd.dragging
                            NumberAnimation {
                                duration: Theme.animFast
                                easing.type: Easing.OutCubic
                            }
                        }
                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.animFast
                            }
                        }
                    }

                    Rectangle {
                        visible: root.hundredFrac > 0
                        anchors {
                            top: parent.top
                            bottom: parent.bottom
                        }
                        x: Math.round(parent.width * root.hundredFrac) - width / 2
                        width: Math.max(2, Math.round(Theme.borderWidth))
                        color: Theme.panelBorder
                        opacity: 0.95
                        z: 2
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    preventStealing: true
                    onPressed: event => {
                        Osd.beginDrag();
                        root.applyAt(event.x, width);
                    }
                    onPositionChanged: event => {
                        if (!pressed)
                            return;
                        root.applyAt(event.x, width);
                    }
                    onReleased: Osd.endDrag()
                    onCanceled: Osd.endDrag()
                }
            }

            Text {
                text: (Osd.kind === "volume" && Osd.muted) ? "Muted" : (Osd.value + "%")
                color: root.overHundred ? Theme.urgent : Theme.text
                font.family: Theme.fontFamily
                font.pointSize: Theme.fontPointSize
                Layout.preferredWidth: Math.round(56 * Theme.uiScale / 1.5)
                horizontalAlignment: Text.AlignRight
            }
        }
    }
}
