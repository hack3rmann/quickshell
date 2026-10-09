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
    // Stay created; only take keyboard while a menu is open on this output.
    visible: true

    WlrLayershell.namespace: "quickshell-menu-keys"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // Empty mask — pointer passes through to the PopupWindow underneath.
    mask: emptyMask

    Region {
        id: emptyMask
    }

    function send(action) {
        if (root.active)
            BarMenus.emitKey(action);
    }

    Shortcut {
        sequences: ["Escape"]
        enabled: root.active
        onActivated: root.send("escape")
    }
    Shortcut {
        sequences: ["J", "j"]
        enabled: root.active
        onActivated: root.send("down")
    }
    Shortcut {
        sequences: ["K", "k"]
        enabled: root.active
        onActivated: root.send("up")
    }
    Shortcut {
        sequences: ["Return", "Enter"]
        enabled: root.active
        onActivated: root.send("activate")
    }
    Shortcut {
        sequences: ["X", "x"]
        enabled: root.active
        onActivated: root.send("dismiss")
    }
    Shortcut {
        sequences: ["O", "o"]
        enabled: root.active
        onActivated: root.send("power")
    }
    Shortcut {
        sequences: ["S", "s"]
        enabled: root.active
        onActivated: root.send("scan")
    }
}
