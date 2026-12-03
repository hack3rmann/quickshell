pragma Singleton
import QtQuick
import Quickshell

Item {
    id: root

    property bool showing: false
    property string kind: "volume" // "volume" | "brightness"
    property int value: 0
    property bool muted: false
    property bool dragging: false
    property bool hovered: false
    readonly property bool autoHidePaused: root.dragging || (root.kind === "volume" && root.hovered)
    // 150% track unlocked by dragging past 100%; cleared when the OSD hides.
    property bool volumeExpanded: false

    readonly property int hideMs: 1500
    readonly property int volumeMax: 150

    function showVolume(level, isMuted) {
        root.kind = "volume";
        root.value = Math.max(0, Math.min(root.volumeMax, Math.round(level)));
        // IPC may pass a real bool or the strings "true"/"false" (non-empty
        // "false" is truthy in JS — never use !!isMuted alone).
        root.muted = isMuted === true || isMuted === "true" || isMuted === 1;
        root.reveal();
    }

    function showBrightness(level) {
        root.kind = "brightness";
        root.value = Math.max(0, Math.min(100, Math.round(level)));
        root.muted = false;
        root.reveal();
    }

    function expandVolumeScale() {
        if (root.kind === "volume")
            root.volumeExpanded = true;
    }

    function applyVolume(level) {
        const cap = root.volumeExpanded ? root.volumeMax : 100;
        const v = Math.max(0, Math.min(cap, Math.round(level)));
        root.kind = "volume";
        root.value = v;
        root.muted = false;
        root.reveal();
        Quickshell.execDetached(["pamixer", "-u"]);
        Quickshell.execDetached(["pamixer", "--set-volume", String(v), "--allow-boost", "--set-limit", String(root.volumeMax)]);
    }

    function applyBrightness(level) {
        const v = Math.max(1, Math.min(100, Math.round(level)));
        root.kind = "brightness";
        root.value = v;
        root.muted = false;
        root.reveal();
        Quickshell.execDetached(["brightnessctl", "set", v + "%"]);
    }

    function beginDrag() {
        root.dragging = true;
        root.showing = true;
    }

    function endDrag() {
        root.dragging = false;
    }

    onAutoHidePausedChanged: {
        if (root.autoHidePaused)
            hideTimer.stop();
        else if (root.showing)
            hideTimer.restart();
    }

    function reveal() {
        root.showing = true;
        if (!root.autoHidePaused)
            hideTimer.restart();
    }

    function hide() {
        if (root.autoHidePaused)
            return;
        root.showing = false;
        root.volumeExpanded = false;
    }

    Timer {
        id: hideTimer
        interval: root.hideMs
        repeat: false
        onTriggered: root.hide()
    }
}
