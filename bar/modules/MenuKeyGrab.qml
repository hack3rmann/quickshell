import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.bar

// Layer-shell keyboard grab for PopupWindow menus opened without a seat serial (qs ipc).
PanelWindow {
    id: root

    property string screenName: ""

    readonly property bool active: BarMenus.anyOpen && (!screenName || screenName === BarMenus.focusedOutput)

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

    // Keep a 1×1 input region so the surface can actually receive keys.
    // Pointer still effectively passes through (corner pixel only).
    mask: keyMask

    Region {
        id: keyMask
        item: keyPixel
    }

    onActiveChanged: {
        if (active)
            keyScope.forceActiveFocus();
        else
            keyScope.focus = false;
    }

    function send(action) {
        if (root.active)
            BarMenus.emitKey(action);
    }

    // Invisible focus sink — Keys need an activeFocus item, not just layer Exclusive.
    FocusScope {
        id: keyScope
        x: 0
        y: 0
        width: 1
        height: 1
        focus: root.active

        // Tiny real item for the mask region.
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
