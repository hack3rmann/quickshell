pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    readonly property int barCount: 14
    // 0–7 levels shared by every bar Cava widget.
    property var levels: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    property bool active: false

    function levelsSilent(lv) {
        for (let i = 0; i < lv.length; i++) {
            if (lv[i] > 0)
                return false;
        }
        return true;
    }

    // One cava for the whole shell — two pulse captures race and one freezes.
    Process {
        id: cavaProc
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/WaybarCava.sh"]
        running: true
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                const chars = "▁▂▃▄▅▆▇█";
                const next = [];
                for (let i = 0; i < data.length; i++) {
                    const idx = chars.indexOf(data[i]);
                    if (idx >= 0)
                        next.push(idx);
                }
                if (next.length !== root.barCount)
                    return;
                root.levels = next;
                if (!root.levelsSilent(next)) {
                    hideTimer.stop();
                    root.active = true;
                } else if (root.active && !hideTimer.running) {
                    hideTimer.start();
                }
            }
        }
    }

    Timer {
        id: hideTimer
        interval: 1200
        onTriggered: root.active = false
    }
}
