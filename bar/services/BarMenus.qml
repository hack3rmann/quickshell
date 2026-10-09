pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// IPC-driven toggles for bar popups (WiFi / Bluetooth) on the focused output.
Item {
    id: root

    property string focusedOutput: ""
    property int wifiGen: 0
    property int btGen: 0
    property string pending: ""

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
