//@ pragma UseQApplication
//@ pragma IconTheme Adwaita
import QtQml
import Quickshell
import Quickshell.Io
import qs.launcher
import qs.bar
import qs.bar.modules
import qs.notifications
import qs.wallpaper
import qs.osd

ShellRoot {
    id: shell

    property bool launcherOpen: false
    property string focusedOutput: ""

    function openLauncher() {
        if (focusProbe.running)
            focusProbe.running = false;
        focusProbe.running = true;
    }

    function closeLauncher() {
        launcherOpen = false;
    }

    function toggleLauncher() {
        if (launcherOpen)
            closeLauncher();
        else
            openLauncher();
    }

    Process {
        id: focusProbe
        command: ["niri", "msg", "-j", "focused-output"]
        running: false
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    shell.focusedOutput = JSON.parse(text).name;
                } catch (e) {
                    console.warn("focused-output parse failed:", e);
                }
                shell.launcherOpen = true;
            }
        }
    }

    IpcHandler {
        target: "gameMode"

        function toggle(): void {
            GameMode.enabled = !GameMode.enabled;
        }
    }

    IpcHandler {
        target: "launcher"

        function toggle(): void {
            shell.toggleLauncher();
        }

        function open(): void {
            shell.openLauncher();
        }

        function close(): void {
            shell.closeLauncher();
        }
    }

    IpcHandler {
        target: "notifs"

        function toggle(): void {
            Notifs.toggleCenter();
        }

        function toggleDnd(): void {
            Notifs.toggleDnd();
        }

        function clear(): void {
            Notifs.clearAll();
        }
    }

    IpcHandler {
        target: "wifi"

        function toggle(): void {
            BarMenus.toggleWifi();
        }
    }

    IpcHandler {
        target: "bluetooth"

        function toggle(): void {
            BarMenus.toggleBluetooth();
        }
    }

    IpcHandler {
        target: "wallpaper"

        function toggle(): void {
            Wallpapers.toggle();
        }

        function open(): void {
            Wallpapers.openPicker();
        }

        function close(): void {
            Wallpapers.close();
        }
    }

    IpcHandler {
        target: "osd"

        function volume(level: int, muted: bool): void {
            Osd.showVolume(level, muted);
        }

        function brightness(level: int): void {
            Osd.showBrightness(level);
        }
    }

    // One launcher surface per screen (blur stays attached when switching outputs).
    Variants {
        model: Quickshell.screens

        Launcher {
            required property var modelData
            screen: modelData
            opened: shell.launcherOpen && modelData.name === shell.focusedOutput
            onCloseRequested: shell.closeLauncher()
        }
    }

    // Wallpaper parallelogram ring on the focused output.
    Variants {
        model: Quickshell.screens

        WallpaperPicker {
            required property var modelData
            screen: modelData
            opened: Wallpapers.open && modelData.name === Wallpapers.focusedOutput
            onCloseRequested: Wallpapers.close()
        }
    }

    // Toast stack on every monitor (top-center under the bar).
    Variants {
        model: Quickshell.screens

        ToastStack {
            required property var modelData
            screen: modelData
        }
    }

    // Volume / brightness OSD on every monitor (bottom-center).
    Variants {
        id: osdPopups
        model: Quickshell.screens

        OsdPopup {
            required property var modelData
            screen: modelData
        }
    }

    Binding {
        target: Osd
        property: "hovered"
        value: osdPopups.instances.some(popup => popup.hovered)
    }

    // Notification center centered under the bar on the focused output.
    Variants {
        model: Quickshell.screens

        NotificationCenter {
            required property var modelData
            screen: modelData
            opened: Notifs.centerOpen && modelData.name === Notifs.focusedOutput
            onCloseRequested: Notifs.closeCenter()
        }
    }

    // Status bar on every monitor.
    Variants {
        model: Quickshell.screens

        Bar {
            required property var modelData
            screen: modelData
        }
    }

    // Keyboard grab for WiFi/BT PopupWindows (ipc open has no seat serial).
    Variants {
        model: Quickshell.screens

        MenuKeyGrab {
            required property var modelData
            screen: modelData
            screenName: modelData.name
        }
    }
}
