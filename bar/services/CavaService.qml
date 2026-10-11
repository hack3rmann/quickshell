pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    readonly property int barCount: 14
    // Matches WaybarCava.sh ascii_max_range (0–maxLevel inclusive).
    readonly property int maxLevel: 31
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
                // "0;4;12;31;..." — ascii_max_range levels from cava.
                const parts = data.trim().split(";");
                const next = [];
                for (let i = 0; i < parts.length; i++) {
                    if (parts[i] === "")
                        continue;
                    const n = parseInt(parts[i], 10);
                    if (isNaN(n))
                        return;
                    next.push(Math.max(0, Math.min(root.maxLevel, n)));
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
