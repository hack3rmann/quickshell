pragma Singleton
import QtQuick

Item {
    id: root

    property bool showing: false
    property string kind: "volume" // "volume" | "brightness"
    property int value: 0
    property bool muted: false

    readonly property int hideMs: 1500

    function showVolume(level, isMuted) {
        root.kind = "volume";
        root.value = Math.max(0, Math.round(level));
        root.muted = !!isMuted;
        root.reveal();
    }

    function showBrightness(level) {
        root.kind = "brightness";
        root.value = Math.max(0, Math.min(100, Math.round(level)));
        root.muted = false;
        root.reveal();
    }

    function reveal() {
        root.showing = true;
        hideTimer.restart();
    }

    function hide() {
        root.showing = false;
    }

    Timer {
        id: hideTimer
        interval: root.hideMs
        repeat: false
        onTriggered: root.hide()
    }
}
