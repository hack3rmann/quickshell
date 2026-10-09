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

    signal wifiKey(string action)
    signal btKey(string action)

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
