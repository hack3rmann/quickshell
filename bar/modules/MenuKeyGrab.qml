import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.bar

// Layer-shell keyboard grab + outside-click dismiss for WiFi/BT PopupWindows.
// grabFocus on those popups steals keys / breaks ipc opens (no seat serial), so
// click-away lives here: fullscreen input mask with a hole over the open panel.
PanelWindow {
    id: root

    property string screenName: ""

    readonly property bool active: BarMenus.anyOpen && (!screenName || screenName === BarMenus.focusedOutput)
    readonly property bool clickAway: BarMenus.anyOpen
    readonly property bool hasHole: BarMenus.dismissW > 0 && BarMenus.dismissH > 0 && BarMenus.dismissOutput === root.screenName
    readonly property real holeX: BarMenus.dismissX - (root.screen ? root.screen.x : 0)
    readonly property real holeY: BarMenus.dismissY - (root.screen ? root.screen.y : 0)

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

    WlrLayershell.namespace: "quickshell-menu-keys"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    mask: root.clickAway ? dismissMask : keyMask

    Region {
        id: keyMask
        item: keyPixel
    }

    Region {
        id: dismissMask
        item: cover

        Region {
            x: Math.round(root.holeX)
            y: Math.round(root.holeY)
            width: root.hasHole ? Math.round(BarMenus.dismissW) : 0
            height: root.hasHole ? Math.round(BarMenus.dismissH) : 0
            intersection: Intersection.Subtract
        }
    }

    onActiveChanged: {
        if (active)
            keyScope.forceActiveFocus();
        else
            keyScope.focus = false;
    }

    function send(action) {
        if (root.active || (action === "escape" && root.clickAway))
            BarMenus.emitKey(action);
    }

    // Geometry for the dismiss mask (fullscreen when menus are open).
    Item {
        id: cover
        anchors.fill: parent
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.clickAway
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onPressed: event => {
            BarMenus.emitKey("escape");
            event.accepted = true;
        }
    }

    // Invisible focus sink — Keys need an activeFocus item, not just layer Exclusive.
    FocusScope {
        id: keyScope
        x: 0
        y: 0
        width: 1
        height: 1
        focus: root.active

        // Tiny real item for the idle mask region.
        Item {
            id: keyPixel
            width: 1
            height: 1
        }

        Keys.onPressed: event => {
            if (!root.active)
                return;

            let action = "";
            if (event.key === Qt.Key_Escape)
                action = "escape";
            else if (event.key === Qt.Key_J)
                action = "down";
            else if (event.key === Qt.Key_K)
                action = "up";
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                action = "activate";
            else if (event.key === Qt.Key_X)
                action = "dismiss";
            else if (event.key === Qt.Key_O)
                action = "power";
            else if (event.key === Qt.Key_S)
                action = "scan";
            else
                return;

            root.send(action);
            event.accepted = true;
        }
    }

    // Fallback matching notification-center Shortcut style.
    Shortcut {
        sequence: "Escape"
        enabled: root.active
        onActivated: root.send("escape")
    }
    Shortcut {
        sequence: "J"
        enabled: root.active
        onActivated: root.send("down")
    }
    Shortcut {
        sequence: "K"
        enabled: root.active
        onActivated: root.send("up")
    }
    Shortcut {
        sequence: "Return"
        enabled: root.active
        onActivated: root.send("activate")
    }
    Shortcut {
        sequence: "Enter"
        enabled: root.active
        onActivated: root.send("activate")
    }
    Shortcut {
        sequence: "X"
        enabled: root.active
        onActivated: root.send("dismiss")
    }
    Shortcut {
        sequence: "O"
        enabled: root.active
        onActivated: root.send("power")
    }
    Shortcut {
        sequence: "S"
        enabled: root.active
        onActivated: root.send("scan")
    }
}
