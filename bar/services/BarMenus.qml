pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// IPC toggles + keyboard routing for bar WiFi/Bluetooth popups.
Item {
    id: root

    property string focusedOutput: ""
    property int wifiGen: 0
    property int btGen: 0
    property string pending: ""

    property bool wifiOpen: false
    property bool btOpen: false
    readonly property bool anyOpen: wifiOpen || btOpen

    // Global-screen rect of the open WiFi/BT panel — MenuKeyGrab cuts this out of
    // its click-away mask so the popup still receives pointer events.
    property string dismissOutput: ""
    property real dismissX: 0
    property real dismissY: 0
    property real dismissW: 0
    property real dismissH: 0

    signal wifiKey(string action)
    signal btKey(string action)

    function setDismissRect(outputName, x, y, w, h) {
        root.dismissOutput = outputName || "";
        root.dismissX = x;
        root.dismissY = y;
        root.dismissW = Math.max(0, w);
        root.dismissH = Math.max(0, h);
    }

    function clearDismissRect() {
        root.dismissOutput = "";
        root.dismissW = 0;
        root.dismissH = 0;
    }

    function toggleWifi() {
        root.pending = "wifi";
        root.probeFocus();
    }

    function toggleBluetooth() {
        root.pending = "bt";
        root.probeFocus();
    }

    function probeFocus() {
        if (focusProbe.running)
            focusProbe.running = false;
        focusProbe.running = true;
    }

    function setWifiOpen(open, outputName) {
        if (open) {
            if (outputName)
                root.focusedOutput = outputName;
            root.btOpen = false;
            root.wifiOpen = true;
        } else if (!outputName || outputName === root.focusedOutput) {
            root.wifiOpen = false;
            if (!root.btOpen)
                root.clearDismissRect();
        }
    }

    function setBtOpen(open, outputName) {
        if (open) {
            if (outputName)
                root.focusedOutput = outputName;
            root.wifiOpen = false;
            root.btOpen = true;
        } else if (!outputName || outputName === root.focusedOutput) {
            root.btOpen = false;
            if (!root.wifiOpen)
                root.clearDismissRect();
        }
    }

    function emitKey(action) {
        if (root.wifiOpen)
            root.wifiKey(action);
        else if (root.btOpen)
            root.btKey(action);
    }

    Process {
        id: focusProbe
        command: ["niri", "msg", "-j", "focused-output"]
        running: false
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    root.focusedOutput = JSON.parse(text).name;
                } catch (e) {
                    console.warn("barmenus focused-output parse failed:", e);
                }
                if (root.pending === "wifi")
                    root.wifiGen++;
                else if (root.pending === "bt")
                    root.btGen++;
                root.pending = "";
            }
        }
    }
}
