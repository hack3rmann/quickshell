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
    acceptedButtons: Qt.LeftButton | Qt.RightButton

    property bool active: false
    property bool busy: false
    signal activated

    // gammastep -x blocks until killed on this compositor, so never wait on it
    // before starting. pkill the daemon, then start; use a timed -x only when stopping.
    function startDim(brightness) {
        Quickshell.execDetached([
            "sh", "-c",
            "pkill -x gammastep >/dev/null 2>&1; sleep 0.1; " +
            "exec gammastep -m wayland -l 0:0 -t 6500:6500 -P -r -b " + String(brightness)
        ]);
    }

    function stopDim() {
        Quickshell.execDetached(["pkill", "-x", "gammastep"]);
        Quickshell.execDetached(["timeout", "0.3", "gammastep", "-x"]);
    }

    onClicked: mouse => {
        if (root.busy)
            return;
        root.busy = true;
        if (mouse.button === Qt.RightButton) {
            root.startDim(0.3);
        } else if (root.active) {
            root.stopDim();
        } else {
            root.startDim(0.1);
        }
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
        interval: 400
        repeat: false
        onTriggered: {
            root.refresh();
            root.busy = false;
        }
    }

    Process {
        id: probe
        command: ["pgrep", "-x", "gammastep"]
        running: false
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                root.active = text.trim().length > 0;
            }
        }
        // pgrep exits 1 when nothing matches — still treat empty stdout as off.
        onExited: code => {
            if (code !== 0)
                root.active = false;
        }
    }

    BarText {
        id: label
        anchors.centerIn: parent
        text: "󰃝"
        color: root.active ? Theme.text : Theme.muted
        scale: root.pressed ? Theme.pressScale : (root.containsMouse ? Theme.hoverScale : 1.0)
        opacity: root.busy ? 0.6 : 1.0
    }
}
