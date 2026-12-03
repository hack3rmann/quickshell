import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.bar
import qs.wallpaper

PanelWindow {
    id: root

    property bool opened: false

    signal closeRequested

    readonly property real bandHeight: Math.round(height * 0.48)
    readonly property real cardHeight: Math.round(bandHeight * 0.58)
    // Pitch = card width so PathView centers sit flush (no gap between cards).
    readonly property real cardWidth: Math.round(cardHeight * 0.62)
    readonly property real cardSkew: 0.32
    readonly property real cardPitch: cardWidth
    readonly property real selectedScale: 1.55
    // Positive X-shear shifts visual mass right — bias the PathView highlight left to compensate.
    readonly property real centerBiasX: Math.round(cardHeight * cardSkew * 0.45)
    readonly property bool stripReady: opened && Wallpapers.modelReady && root.width > 100 && root.height > 100
    // Freeze PathView geometry after first good layout so width/pathItemCount churn can't jump the ring.
    property bool layoutFrozen: false
    property int frozenPathCount: 7
    property real frozenPitch: 1
    property real frozenBias: 0
    readonly property string selectedName: {
        if (!opened || Wallpapers.count <= 0)
            return "";
        const item = Wallpapers.itemAt(Wallpapers.selectedIndex);
        return item ? (item.name || "") : "";
    }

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
        // PathView's centered item is authoritative — avoids selectedIndex lag.
        const idx = pathView.count > 0 ? pathView.currentIndex : Wallpapers.selectedIndex;
        Wallpapers.selectedIndex = idx;
        Wallpapers.apply(idx, allMonitors);
    }

    function freezeLayout() {
        if (root.width <= 100 || root.height <= 100)
            return;
        root.frozenPitch = root.cardPitch;
        root.frozenBias = root.centerBiasX;
        root.frozenPathCount = Math.max(5, Math.ceil(root.width / Math.max(1, root.frozenPitch)) + 2);
        root.layoutFrozen = true;
        Qt.callLater(root.syncIndexFromPath);
    }

    onOpenedChanged: {
        if (opened) {
            root.layoutFrozen = false;
            keyScope.forceActiveFocus();
            if (root.stripReady)
                root.freezeLayout();
            else
                layoutKick.restart();
        } else {
            keyScope.focus = false;
            root.layoutFrozen = false;
            layoutKick.stop();
        }
    }

    onStripReadyChanged: {
        if (root.stripReady && !root.layoutFrozen)
            root.freezeLayout();
    }

    Timer {
        id: layoutKick
        interval: 16
        repeat: true
        onTriggered: {
            if (!root.opened) {
                stop();
                return;
            }
            if (root.stripReady) {
                root.freezeLayout();
                stop();
            }
        }
    }

    Connections {
        target: Wallpapers
        function onSelectedIndexChanged() {
            if (root.opened && pathView.count > 0 && pathView.currentIndex !== Wallpapers.selectedIndex)
                pathView.currentIndex = Wallpapers.selectedIndex;
        }
        function onModelReadyChanged() {
            if (Wallpapers.modelReady && root.opened)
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

        // Shortcuts below own the bindings — Keys only blocks Tab focus traversal.
        Keys.onPressed: event => {
            if (!root.opened)
                return;
            if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                event.accepted = true;
            }
        }

        // Full-width ring band + caption under the focused card.
        Column {
            id: bandCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Math.round(14 * Theme.uiScale / 1.5)

            Item {
                id: band
                width: parent.width
                height: root.bandHeight

                // Swallow empty-band clicks so dim MouseArea doesn't close when interacting.
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton
                    onClicked: {}
                }

                // Mouse wheel steps the ring (same as Left/Right).
                WheelHandler {
                    enabled: root.opened
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: event => {
                        if (event.angleDelta.y < 0 || event.angleDelta.x < 0)
                            root.step(1);
                        else if (event.angleDelta.y > 0 || event.angleDelta.x > 0)
                            root.step(-1);
                        event.accepted = true;
                    }
                }

                PathView {
                    id: pathView
                    anchors.fill: parent
                    clip: false
                    visible: root.layoutFrozen
                    opacity: root.layoutFrozen ? 1 : 0
                    model: Wallpapers.model
                    pathItemCount: root.layoutFrozen ? root.frozenPathCount : 7
                    preferredHighlightBegin: 0.5
                    preferredHighlightEnd: 0.5
                    highlightMoveDuration: Theme.motionDuration(300)
                    highlightRangeMode: PathView.StrictlyEnforceRange
                    snapMode: PathView.SnapToItem
                    interactive: false
                    focus: false

                    path: Path {
                        // Length = pitch * pathItemCount so adjacent card centers are one pitch apart.
                        startX: pathView.width * 0.5 - root.frozenBias - root.frozenPitch * pathView.pathItemCount * 0.5
                        startY: pathView.height * 0.5
                        PathLine {
                            x: pathView.width * 0.5 - root.frozenBias + root.frozenPitch * pathView.pathItemCount * 0.5
                            y: pathView.height * 0.5
                        }
                    }

                    onCurrentIndexChanged: {
                        if (root.opened && root.layoutFrozen && Wallpapers.selectedIndex !== currentIndex)
                            Wallpapers.selectedIndex = currentIndex;
                    }

                    delegate: Item {
                        id: del
                        required property int index
                        required property string path
                        required property string thumbUrl
                        required property string name
                        required property bool isRandom

                        // Width is the pitch — PathView places centers this far apart (no gap).
                        width: root.frozenPitch
                        height: root.cardHeight
                        z: PathView.isCurrentItem ? 10 : 1
                        scale: PathView.isCurrentItem ? root.selectedScale : 1.0
                        opacity: 1

                        Behavior on scale {
                            NumberAnimation {
                                duration: Theme.animNormal
                                easing.type: Easing.OutCubic
                            }
                        }

                        WallpaperCard {
                            anchors.centerIn: parent
                            width: root.cardWidth
                            height: root.cardHeight
                            skew: root.cardSkew
                            // Random keeps its locked model thumbUrl; others follow thumbMap.
                            thumbUrl: del.isRandom ? del.thumbUrl : Wallpapers.thumbUrlFor(del.path, del.thumbUrl)
                            isRandom: del.isRandom
                            selected: PathView.isCurrentItem
                            onActivated: allMonitors => {
                                Wallpapers.selectedIndex = del.index;
                                pathView.currentIndex = del.index;
                                Wallpapers.apply(del.index, allMonitors);
                            }
                        }
                    }
                }
            }

            Text {
                id: caption
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width * 0.6, Math.round(520 * Theme.uiScale / 1.5))
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideMiddle
                visible: root.opened && root.selectedName.length > 0
                text: root.selectedName
                color: Theme.text
                font.family: Theme.fontFamily
                font.pointSize: Theme.fontPointSize * 1.15
                font.bold: true
                opacity: 1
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
        onActivated: root.applyFocused(true)
    }
    Shortcut {
        sequence: "Enter"
        enabled: root.opened
        onActivated: root.applyFocused(true)
    }
    Shortcut {
        sequence: "Shift+Return"
        enabled: root.opened
        onActivated: root.applyFocused(false)
    }
    Shortcut {
        sequence: "Shift+Enter"
        enabled: root.opened
        onActivated: root.applyFocused(false)
    }
    Shortcut {
        sequence: "R"
        enabled: root.opened
        onActivated: Wallpapers.applyRandomFocused()
    }
}
