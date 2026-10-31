import QtQuick
import Quickshell
import Quickshell.Io
import qs.bar

MouseArea {
    id: root
    implicitWidth: label.implicitWidth + Theme.modulePadH
    implicitHeight: Theme.barHeight
    cursorShape: Qt.PointingHandCursor
    hoverEnabled: true

    // NM OpenVPN profile name — no secrets here. Defaults to svarov.
    property string connectionName: "svarov"
    property string glyph: "󰒍"
    property bool active: false
    property bool busy: false
    signal activated

    onClicked: {
        if (root.busy)
            return;
        root.busy = true;
        Quickshell.execDetached([
            "nmcli", "connection", root.active ? "down" : "up", root.connectionName
        ]);
        // Re-probe shortly after NM settles.
        refreshKick.restart();
        root.activated();
    }

    function refresh() {
        if (probe.running)
            probe.running = false;
        probe.running = true;
    }

    Timer {
        interval: 2500
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    Timer {
        id: refreshKick
        interval: 800
        repeat: false
        onTriggered: {
            root.refresh();
            root.busy = false;
        }
    }

    Process {
        id: probe
        command: ["nmcli", "-t", "-f", "NAME", "connection", "show", "--active"]
        running: false
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                const name = root.connectionName;
                const lines = text.trim().split("\n");
                let on = false;
                for (let i = 0; i < lines.length; i++) {
                    if (lines[i] === name) {
                        on = true;
                        break;
                    }
                }
                root.active = on;
            }
        }
    }

    BarText {
        id: label
        anchors.centerIn: parent
        text: root.glyph
        color: root.active ? Theme.text : Theme.muted
        scale: root.pressed ? Theme.pressScale : (root.containsMouse ? Theme.hoverScale : 1.0)
        opacity: root.busy ? 0.6 : 1.0
    }
}
