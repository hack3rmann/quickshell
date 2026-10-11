import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Wayland
import qs.bar

PanelWindow {
    id: root

    property var anchorItem: null
    property string screenName: ""
    property bool isOpen: false
    property int focusIndex: -1
    property int hoverIndex: -1
    // Screen-local position under the bar button.
    property int panelX: 0
    property int panelY: 0

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property real panelWidth: Math.round(320 * Theme.uiScale / 1.5)
    readonly property real listMaxHeight: Math.round(280 * Theme.uiScale / 1.5)

    // Overlay layer-shell (not xdg_popup) so the menu clears fullscreen apps,
    // matching launcher / notification center. Keys still come from MenuKeyGrab.
    anchors {
        left: true
        top: true
    }
    margins {
        left: root.panelX
        top: root.panelY
    }

    implicitWidth: Math.max(1, blurPad.width)
    implicitHeight: Math.max(1, blurPad.height)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    focusable: false
    visible: false

    WlrLayershell.namespace: "quickshell-bluetooth"
    WlrLayershell.layer: WlrLayer.Overlay

    mask: root.visible ? panelMask : emptyMask

    Region {
        id: emptyMask
    }

    Region {
        id: panelMask
        item: blurPad
    }

    property bool blurActive: false
    property int blurGen: 0
    // Binding only — assigning BackgroundEffect.blurRegion in JS breaks it after first open.
    BackgroundEffect.blurRegion: {
        if (!root.blurActive)
            return null;
        void root.blurGen;
        return blurRegion;
    }

    Region {
        id: blurRegion
        item: blurPad
        radius: Theme.radius
    }

    function reposition() {
        if (!root.anchorItem || !root.screen)
            return;
        const g = root.anchorItem.mapToGlobal(0, 0);
        const sw = root.screen.width;
        const w = Math.max(1, blurPad.width);
        let x = Math.round(g.x - root.screen.x);
        // Same bar clearance as NotificationCenter.stackTop, plus an extra menuPad
        // so the menus sit a touch lower than the center panel.
        let y = Math.round(Theme.marginTop + Theme.barHeight + Theme.popupGap + Theme.menuPad * 2);
        x = Math.max(0, Math.min(x, Math.max(0, sw - w)));
        y = Math.max(0, y);
        root.panelX = x;
        root.panelY = y;
    }

    function syncDismissHole() {
        if (!root.isOpen || blurPad.width <= 0 || blurPad.height <= 0) {
            BarMenus.clearDismissRect();
            return;
        }
        const p = blurPad.mapToGlobal(0, 0);
        BarMenus.setDismissRect(root.screenName, p.x, p.y, blurPad.width, blurPad.height);
    }

    function open() {
        if (!root.anchorItem)
            return;
        closeTimer.stop();
        root.resetFocus();
        root.reposition();
        root.visible = true;
        root.isOpen = true;
        root.blurActive = true;
        blurKick.restart();
        reveal.show();
        dismissSync.restart();
        dismissSyncLate.restart();
        Qt.callLater(() => {
            if (root.isOpen)
                root.reposition();
        });
    }

    function close() {
        if (!root.visible && !root.isOpen)
            return;
        if (root.adapter && root.adapter.discovering)
            root.adapter.discovering = false;
        root.resetFocus();
        root.isOpen = false;
        root.blurActive = false;
        BarMenus.clearDismissRect();
        reveal.hide();
        closeTimer.restart();
    }

    onVisibleChanged: {
        if (visible)
            return;
        closeTimer.stop();
        if (root.isOpen)
            root.isOpen = false;
        root.blurActive = false;
        root.resetFocus();
    }

    Timer {
        id: closeTimer
        interval: Theme.animPopup
        repeat: false
        onTriggered: root.visible = false
    }

    Timer {
        id: blurKick
        interval: 16
        repeat: false
        onTriggered: {
            if (root.blurActive)
                root.blurGen++;
        }
    }

    Timer {
        id: dismissSync
        interval: 16
        repeat: false
        onTriggered: root.syncDismissHole()
    }

    Timer {
        id: dismissSyncLate
        interval: 64
        repeat: false
        onTriggered: root.syncDismissHole()
    }

    readonly property var sortedDevices: {
        const raw = Bluetooth.devices ? (Bluetooth.devices.values || []) : [];
        const list = [];
        for (let i = 0; i < raw.length; i++)
            list.push(raw[i]);
        list.sort(function (a, b) {
            const ac = a.connected ? 0 : (a.paired ? 1 : 2);
            const bc = b.connected ? 0 : (b.paired ? 1 : 2);
            if (ac !== bc)
                return ac - bc;
            const an = (a.name || a.deviceName || a.address || "").toLowerCase();
            const bn = (b.name || b.deviceName || b.address || "").toLowerCase();
            return an < bn ? -1 : (an > bn ? 1 : 0);
        });
        return list;
    }

    function deviceLabel(dev) {
        return dev.name || dev.deviceName || dev.address || "Unknown";
    }

    function deviceStatus(dev) {
        if (dev.pairing)
            return "pairing…";
        if (dev.state === BluetoothDeviceState.Connecting)
            return "connecting…";
        if (dev.state === BluetoothDeviceState.Disconnecting)
            return "disconnecting…";
        if (dev.connected)
            return "connected";
        if (dev.paired)
            return "paired";
        return "available";
    }

    function toggleDevice(dev) {
        if (!dev)
            return;
        if (dev.connected) {
            dev.disconnect();
            return;
        }
        if (!dev.paired && !dev.bonded)
            dev.pair();
        dev.connect();
    }

    readonly property int listCount: root.adapter && root.adapter.enabled ? root.sortedDevices.length : 0

    function resetFocus() {
        root.focusIndex = -1;
        root.hoverIndex = -1;
    }

    function activeIndex() {
        if (root.focusIndex >= 0 && root.focusIndex < root.listCount)
            return root.focusIndex;
        if (root.hoverIndex >= 0 && root.hoverIndex < root.listCount)
            return root.hoverIndex;
        return -1;
    }

    function ensureIndexVisible(idx) {
        if (idx < 0)
            return;
        const item = listRepeater.itemAt(idx);
        if (!item)
            return;
        const top = item.y;
        const bottom = item.y + item.height;
        if (top < flick.contentY)
            flick.contentY = Math.max(0, top);
        else if (bottom > flick.contentY + flick.height)
            flick.contentY = Math.max(0, bottom - flick.height);
    }

    function selectDown() {
        const n = root.listCount;
        if (n <= 0)
            return;
        if (root.focusIndex < 0)
            root.focusIndex = 0;
        else
            root.focusIndex = Math.min(n - 1, root.focusIndex + 1);
        root.ensureIndexVisible(root.focusIndex);
    }

    function selectUp() {
        const n = root.listCount;
        if (n <= 0)
            return;
        if (root.focusIndex < 0)
            root.focusIndex = n - 1;
        else
            root.focusIndex = Math.max(0, root.focusIndex - 1);
        root.ensureIndexVisible(root.focusIndex);
    }

    function activateFocused() {
        const idx = root.activeIndex();
        if (idx < 0)
            return;
        root.toggleDevice(root.sortedDevices[idx]);
    }

    function dismissFocused() {
        const idx = root.activeIndex();
        if (idx < 0)
            return;
        const dev = root.sortedDevices[idx];
        if (!dev)
            return;
        if (dev.paired || dev.bonded) {
            try {
                dev.forget();
            } catch (e) {}
            return;
        }
        if (dev.connected) {
            try {
                dev.disconnect();
            } catch (e) {}
        }
    }

    function togglePower() {
        if (root.adapter)
            root.adapter.enabled = !root.adapter.enabled;
    }

    function toggleScan() {
        if (root.adapter && root.adapter.enabled)
            root.adapter.discovering = !root.adapter.discovering;
    }

    // Keys arrive via MenuKeyGrab → BarMenus.btKey.
    Connections {
        target: BarMenus
        function onBtKey(action) {
            if (!root.isOpen)
                return;
            switch (action) {
            case "escape":
                root.close();
                break;
            case "down":
                root.selectDown();
                break;
            case "up":
                root.selectUp();
                break;
            case "activate":
                root.activateFocused();
                break;
            case "dismiss":
                root.dismissFocused();
                break;
            case "power":
                root.togglePower();
                break;
            case "scan":
                root.toggleScan();
                break;
            }
        }
    }

    Item {
        id: blurPad
        width: frame.implicitWidth
        height: frame.implicitHeight

        onWidthChanged: {
            if (root.blurActive)
                root.blurGen++;
            if (root.isOpen) {
                root.reposition();
                dismissSync.restart();
            }
        }
        onHeightChanged: {
            if (root.blurActive)
                root.blurGen++;
            if (root.isOpen) {
                root.reposition();
                dismissSync.restart();
            }
        }

        PopupReveal {
            id: reveal
            width: parent.width
            height: parent.height
            implicitWidth: width
            implicitHeight: height

            Rectangle {
                id: frame
                implicitWidth: root.panelWidth
                implicitHeight: contentCol.implicitHeight + Theme.menuPad * 2
                width: implicitWidth
                height: implicitHeight
                radius: Theme.radius
                color: Theme.panelBg
                border.width: Theme.borderWidth
                border.color: Theme.panelBorder
                clip: true

                Column {
                    id: contentCol
                    x: Theme.menuPad
                    y: Theme.menuPad
                    width: root.panelWidth - Theme.menuPad * 2
                    spacing: Theme.menuPad * 1.5

            // Header
            RowLayout {
                width: parent.width
                height: Theme.menuRowHeight
                spacing: Theme.menuPad * 1.25

                Text {
                    text: "Bluetooth"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pointSize: Theme.menuFontPointSize
                    font.bold: true
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    Layout.leftMargin: Theme.menuPad
                    elide: Text.ElideRight
                }

                // Power
                MouseArea {
                    id: powerBtn
                    Layout.preferredWidth: powerLabel.implicitWidth + Theme.menuPad * 2.5
                    Layout.preferredHeight: Theme.menuRowHeight
                    Layout.alignment: Qt.AlignVCenter
                    cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true
                    enabled: !!root.adapter
                    onClicked: {
                        if (root.adapter)
                            root.adapter.enabled = !root.adapter.enabled;
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: Math.max(4, Theme.radius - 4)
                        color: powerBtn.containsMouse ? Theme.selectBg : "transparent"
                        border.width: powerBtn.containsMouse ? Math.max(1, Math.round(Theme.borderWidth * 0.75)) : 0
                        border.color: Theme.panelBorder
                    }

                    Text {
                        id: powerLabel
                        anchors.centerIn: parent
                        text: root.adapter && root.adapter.enabled ? "󰂯 On" : "󰂲 Off"
                        color: powerBtn.containsMouse ? Theme.text : Theme.muted
                        font.family: Theme.fontFamily
                        font.pointSize: Theme.menuFontPointSize
                        font.bold: true
                    }
                }

                // Scan
                MouseArea {
                    id: scanBtn
                    Layout.preferredWidth: scanLabel.implicitWidth + Theme.menuPad * 2.5
                    Layout.preferredHeight: Theme.menuRowHeight
                    Layout.alignment: Qt.AlignVCenter
                    cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true
                    enabled: !!(root.adapter && root.adapter.enabled)
                    onClicked: {
                        if (root.adapter)
                            root.adapter.discovering = !root.adapter.discovering;
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: Math.max(4, Theme.radius - 4)
                        color: scanBtn.containsMouse || (root.adapter && root.adapter.discovering) ? Theme.selectBg : "transparent"
                        border.width: scanBtn.containsMouse ? Math.max(1, Math.round(Theme.borderWidth * 0.75)) : 0
                        border.color: Theme.panelBorder
                        opacity: scanBtn.enabled ? 1 : 0.45
                    }

                    Text {
                        id: scanLabel
                        anchors.centerIn: parent
                        text: root.adapter && root.adapter.discovering ? "󰐰 Stop" : "󰍉 Scan"
                        color: !scanBtn.enabled ? Theme.muted : (scanBtn.containsMouse || (root.adapter && root.adapter.discovering) ? Theme.text : Theme.muted)
                        font.family: Theme.fontFamily
                        font.pointSize: Theme.menuFontPointSize
                        font.bold: true
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Qt.rgba(1, 1, 1, 0.25)
            }

            // Device list
            Flickable {
                id: flick
                width: parent.width
                height: Math.min(Math.max(deviceCol.implicitHeight, Theme.menuRowHeight), root.listMaxHeight)
                contentHeight: deviceCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                flickableDirection: Flickable.VerticalFlick

                Column {
                    id: deviceCol
                    width: flick.width
                    spacing: Theme.menuPad

                    Text {
                        visible: !root.adapter || !root.adapter.enabled
                        width: parent.width
                        height: visible ? implicitHeight + Theme.menuPad : 0
                        text: "Adapter is off"
                        color: Theme.muted
                        font.family: Theme.fontFamily
                        font.pointSize: Theme.menuFontPointSize
                        font.bold: true
                        leftPadding: Theme.menuPad / 2
                        verticalAlignment: Text.AlignVCenter
                    }

                    Text {
                        visible: !!(root.adapter && root.adapter.enabled && root.sortedDevices.length === 0)
                        width: parent.width
                        height: visible ? implicitHeight + Theme.menuPad : 0
                        text: root.adapter && root.adapter.discovering ? "Scanning…" : "No devices"
                        color: Theme.muted
                        font.family: Theme.fontFamily
                        font.pointSize: Theme.menuFontPointSize
                        font.bold: true
                        leftPadding: Theme.menuPad / 2
                        verticalAlignment: Text.AlignVCenter
                    }

                    Repeater {
                        id: listRepeater
                        model: root.adapter && root.adapter.enabled ? root.sortedDevices : []

                        MouseArea {
                            id: row
                            required property var modelData
                            required property int index
                            width: deviceCol.width
                            height: Theme.menuRowHeight * 1.75
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            readonly property bool showRing: root.focusIndex === index || root.hoverIndex === index
                            onEntered: root.hoverIndex = index
                            onExited: {
                                if (root.hoverIndex === index)
                                    root.hoverIndex = -1;
                            }
                            onClicked: event => {
                                root.focusIndex = index;
                                if (event.button === Qt.RightButton) {
                                    if (modelData.paired || modelData.bonded)
                                        modelData.forget();
                                    return;
                                }
                                root.toggleDevice(modelData);
                            }

                            Rectangle {
                                anchors.fill: parent
                                anchors.leftMargin: 2
                                anchors.rightMargin: 2
                                radius: Math.max(4, Theme.radius - 4)
                                color: "transparent"
                                border.width: row.showRing ? Math.max(Theme.borderWidth + 1, Math.round(Theme.borderWidth * 1.5)) : 0
                                border.color: row.showRing ? Theme.text : "transparent"

                                Behavior on border.color {
                                    ColorAnimation {
                                        duration: Theme.animFast
                                        easing.type: Easing.OutCubic
                                    }
                                }
                                Behavior on border.width {
                                    NumberAnimation {
                                        duration: Theme.animFast
                                        easing.type: Easing.OutCubic
                                    }
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Theme.menuPad
                                anchors.rightMargin: Theme.menuPad
                                anchors.topMargin: Theme.menuPad / 3
                                anchors.bottomMargin: Theme.menuPad / 3
                                spacing: Theme.menuIconGap

                                ResolvedIcon {
                                    Layout.preferredWidth: Theme.menuRowHeight * 0.7
                                    Layout.preferredHeight: Theme.menuRowHeight * 0.7
                                    Layout.alignment: Qt.AlignVCenter
                                    implicitSize: Theme.menuRowHeight * 0.7
                                    // Prefer symbolic via Theme.iconCandidates; auto-recolor those only.
                                    // forceMono turns full-color BlueZ icons (breeze audio-headset) into white squares.
                                    candidates: Theme.iconCandidates(modelData.icon || "bluetooth")
                                }

                                Column {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 2

                                    Text {
                                        width: parent.width
                                        text: root.deviceLabel(modelData)
                                        elide: Text.ElideRight
                                        color: Theme.text
                                        font.family: Theme.fontFamily
                                        font.pointSize: Theme.menuFontPointSize
                                        font.bold: true
                                    }

                                    Text {
                                        width: parent.width
                                        text: {
                                            let s = root.deviceStatus(modelData);
                                            if (modelData.batteryAvailable)
                                                s += " · " + Math.round(modelData.battery * 100) + "%";
                                            return s;
                                        }
                                        elide: Text.ElideRight
                                        color: modelData.connected ? Theme.text : Theme.muted
                                        font.family: Theme.fontFamily
                                        font.pointSize: Theme.menuFontPointSize * 0.85
                                        font.bold: true
                                        opacity: 0.85
                                    }
                                }

                                Text {
                                    visible: modelData.connected || modelData.state === BluetoothDeviceState.Connecting
                                    Layout.alignment: Qt.AlignVCenter
                                    text: modelData.connected ? "󰂱" : "…"
                                    color: Theme.text
                                    font.family: Theme.fontFamily
                                    font.pointSize: Theme.menuFontPointSize
                                    font.bold: true
                                }
                            }
                        }
                    }
                }
            }

            // Scanning indicator
            Item {
                id: scanDots
                visible: !!(root.adapter && root.adapter.discovering)
                width: parent.width
                height: visible ? Theme.menuRowHeight * 0.7 : 0

                property int phase: 0

                Timer {
                    running: scanDots.visible
                    interval: 320
                    repeat: true
                    onTriggered: scanDots.phase = (scanDots.phase + 1) % 3
                }

                Row {
                    anchors.centerIn: parent
                    spacing: Math.max(4, Theme.menuPad / 2)

                    Repeater {
                        model: 3
                        Rectangle {
                            required property int index
                            width: Math.max(4, Math.round(Theme.menuPad * 0.45))
                            height: width
                            radius: width / 2
                            color: Theme.text
                            opacity: scanDots.phase === index ? 1.0 : 0.25

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: Theme.animFast
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }
                    }
                }
            }
        }
        }
        }
    }
}
