import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.bar
import qs.wallpaper

PanelWindow {
    id: root

    property bool opened: false

    signal closeRequested

    readonly property real bandHeight: Math.round(height * 0.4)
    readonly property real cardHeight: Math.round(bandHeight * 0.72)
    readonly property real cardWidth: Math.round(cardHeight * 0.72)

    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }

    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    focusable: true
    visible: true

    WlrLayershell.namespace: "quickshell-wallpaper"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    mask: root.opened ? fullMask : emptyMask

    Region {
        id: emptyMask
    }

    Region {
        id: fullMask
        item: maskCover
    }

    Item {
        id: maskCover
        anchors.fill: parent
    }

    function requestClose() {
        root.closeRequested();
    }

    function syncIndexFromPath() {
        if (!root.opened || pathView.count <= 0)
            return;
        if (pathView.currentIndex !== Wallpapers.selectedIndex)
            pathView.currentIndex = Wallpapers.selectedIndex;
    }

    function step(delta) {
        Wallpapers.moveSelection(delta);
        if (pathView.count > 0)
            pathView.currentIndex = Wallpapers.selectedIndex;
    }

    function applyFocused(allMonitors) {
        Wallpapers.apply(Wallpapers.selectedIndex, allMonitors);
    }

    onOpenedChanged: {
        if (opened) {
            keyScope.forceActiveFocus();
            Qt.callLater(root.syncIndexFromPath);
        } else {
            keyScope.focus = false;
        }
    }

    Connections {
        target: Wallpapers
        function onSelectedIndexChanged() {
            if (root.opened && pathView.count > 0 && pathView.currentIndex !== Wallpapers.selectedIndex)
                pathView.currentIndex = Wallpapers.selectedIndex;
        }
        function onCountChanged() {
            if (root.opened)
                Qt.callLater(root.syncIndexFromPath);
        }
    }

    // Dim desktop behind the strip.
    Rectangle {
        anchors.fill: parent
        visible: root.opened
        opacity: root.opened ? 1 : 0
        color: Qt.rgba(0, 0, 0, 0.45)

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.animFast
                easing.type: Easing.OutCubic
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: root.opened
            onClicked: root.requestClose()
        }
    }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: root.opened
        visible: root.opened

        Keys.onPressed: event => {
            if (!root.opened)
                return;

            if (event.key === Qt.Key_Escape) {
                root.requestClose();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Right || event.key === Qt.Key_L || event.key === Qt.Key_Tab) {
                root.step(1);
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Left || event.key === Qt.Key_H || event.key === Qt.Key_Backtab) {
                root.step(-1);
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.applyFocused(!!(event.modifiers & Qt.ShiftModifier));
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_R) {
                Wallpapers.applyRandomFocused();
                event.accepted = true;
                return;
            }
        }

        // Full-width ring band.
        Item {
            id: band
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: root.bandHeight

            // Swallow clicks on the band so dim MouseArea doesn't close when interacting.
            MouseArea {
                anchors.fill: parent
                onClicked: {}
            }

            PathView {
                id: pathView
                anchors.fill: parent
                model: Wallpapers.model
                pathItemCount: Math.min(9, Math.max(3, Math.floor(width / (root.cardWidth * 0.85))))
                preferredHighlightBegin: 0.5
                preferredHighlightEnd: 0.5
                highlightRangeMode: PathView.StrictlyEnforceRange
                snapMode: PathView.SnapToItem
                interactive: false
                focus: false

                path: Path {
                    startX: -root.cardWidth
                    startY: pathView.height * 0.42
                    PathLine {
                        x: pathView.width + root.cardWidth
                        y: pathView.height * 0.42
                    }
                }

                onCurrentIndexChanged: {
                    if (root.opened && Wallpapers.selectedIndex !== currentIndex)
                        Wallpapers.selectedIndex = currentIndex;
                }

                delegate: Item {
                    id: del
                    required property int index
                    required property string thumbUrl
                    required property string name
                    required property bool isRandom
                    required property int thumbGen

                    width: root.cardWidth
                    height: root.cardHeight
                    z: PathView.isCurrentItem ? 10 : 1
                    scale: PathView.isCurrentItem ? 1.12 : 0.82
                    opacity: PathView.isCurrentItem ? 1 : 0.55

                    Behavior on scale {
                        NumberAnimation {
                            duration: Theme.animNormal
                            easing.type: Easing.OutCubic
                        }
                    }
                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.animFast
                            easing.type: Easing.OutCubic
                        }
                    }

                    WallpaperCard {
                        anchors.fill: parent
                        // Force reload when thumb arrives (thumbGen bump).
                        thumbUrl: del.thumbUrl
                        label: del.name
                        isRandom: del.isRandom
                        selected: PathView.isCurrentItem
                        onClicked: {
                            Wallpapers.selectedIndex = del.index;
                            pathView.currentIndex = del.index;
                            Wallpapers.apply(del.index, false);
                        }
                    }
                }
            }
        }
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.opened
        onActivated: root.requestClose()
    }
    Shortcut {
        sequence: "Right"
        enabled: root.opened
        onActivated: root.step(1)
    }
    Shortcut {
        sequence: "Left"
        enabled: root.opened
        onActivated: root.step(-1)
    }
    Shortcut {
        sequence: "L"
        enabled: root.opened
        onActivated: root.step(1)
    }
    Shortcut {
        sequence: "H"
        enabled: root.opened
        onActivated: root.step(-1)
    }
    Shortcut {
        sequence: "Tab"
        enabled: root.opened
        onActivated: root.step(1)
    }
    Shortcut {
        sequence: "Backtab"
        enabled: root.opened
        onActivated: root.step(-1)
    }
    Shortcut {
        sequence: "Return"
        enabled: root.opened
        onActivated: root.applyFocused(false)
    }
    Shortcut {
        sequence: "Enter"
        enabled: root.opened
        onActivated: root.applyFocused(false)
    }
    Shortcut {
        sequence: "Shift+Return"
        enabled: root.opened
        onActivated: root.applyFocused(true)
    }
    Shortcut {
        sequence: "Shift+Enter"
        enabled: root.opened
        onActivated: root.applyFocused(true)
    }
    Shortcut {
        sequence: "R"
        enabled: root.opened
        onActivated: Wallpapers.applyRandomFocused()
    }
}
