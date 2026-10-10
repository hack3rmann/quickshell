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

    readonly property int hideMs: 1500
    readonly property int volumeMax: 150

    function showVolume(level, isMuted) {
        root.kind = "volume";
        root.value = Math.max(0, Math.min(root.volumeMax, Math.round(level)));
        root.muted = !!isMuted;
        root.reveal();
    }

    function showBrightness(level) {
        root.kind = "brightness";
        root.value = Math.max(0, Math.min(100, Math.round(level)));
        root.muted = false;
        root.reveal();
    }

    function applyVolume(level) {
        const v = Math.max(0, Math.min(root.volumeMax, Math.round(level)));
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
        hideTimer.stop();
        root.showing = true;
    }

    function endDrag() {
        root.dragging = false;
        root.reveal();
    }

    function reveal() {
        root.showing = true;
        if (!root.dragging)
            hideTimer.restart();
    }

    function hide() {
        if (root.dragging)
            return;
        root.showing = false;
    }

    Timer {
        id: hideTimer
        interval: root.hideMs
        repeat: false
        onTriggered: root.hide()
    }
}
