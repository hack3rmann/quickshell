import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Networking
import Quickshell.Wayland
import qs.bar

PanelWindow {
    id: root

    property var anchorItem: null
    property string screenName: ""
    property bool isOpen: false
    property var pskTarget: null
    property int focusIndex: -1
    property int hoverIndex: -1
    // Screen-local position under the bar button.
    property int panelX: 0
    property int panelY: 0

    readonly property var wifiDevice: {
        const devices = Networking.devices ? (Networking.devices.values || []) : [];
        for (let i = 0; i < devices.length; i++) {
            if (devices[i].type === DeviceType.Wifi)
                return devices[i];
        }
        return null;
    }

    readonly property bool wifiOn: Networking.wifiEnabled && !!root.wifiDevice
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

    WlrLayershell.namespace: "quickshell-wifi"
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
        // Size may settle after first map — reclamp once.
        Qt.callLater(() => {
            if (root.isOpen)
                root.reposition();
        });
    }

    function close() {
        if (!root.visible && !root.isOpen)
            return;
        if (root.wifiDevice && root.wifiDevice.scannerEnabled)
            root.wifiDevice.scannerEnabled = false;
        root.pskTarget = null;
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

    readonly property int listCount: root.wifiOn ? root.sortedNetworks.length : 0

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
        root.toggleNetwork(root.sortedNetworks[idx]);
    }

    function dismissFocused() {
        const idx = root.activeIndex();
        if (idx < 0)
            return;
        const net = root.sortedNetworks[idx];
        if (!net)
            return;
        if (net.known) {
            try {
                net.forget();
            } catch (e) {}
            root.pskTarget = null;
            return;
        }
        if (net.connected) {
            try {
                net.disconnect();
            } catch (e) {}
            root.pskTarget = null;
        }
    }

    function togglePower() {
        if (Networking.wifiHardwareEnabled)
            Networking.wifiEnabled = !Networking.wifiEnabled;
    }

    function toggleScan() {
        if (root.wifiDevice && Networking.wifiEnabled)
            root.wifiDevice.scannerEnabled = !root.wifiDevice.scannerEnabled;
    }

    // Keys arrive via MenuKeyGrab → BarMenus.wifiKey.
    Connections {
        target: BarMenus
        function onWifiKey(action) {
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

    readonly property var sortedNetworks: {
        const dev = root.wifiDevice;
        const raw = dev && dev.networks ? (dev.networks.values || []) : [];
        const list = [];
        for (let i = 0; i < raw.length; i++)
            list.push(raw[i]);
        list.sort(function (a, b) {
            const ac = a.connected ? 0 : (a.known ? 1 : 2);
            const bc = b.connected ? 0 : (b.known ? 1 : 2);
            if (ac !== bc)
                return ac - bc;
            const as = a.signalStrength || 0;
            const bs = b.signalStrength || 0;
            if (as !== bs)
                return bs - as;
            const an = (a.name || "").toLowerCase();
            const bn = (b.name || "").toLowerCase();
            return an < bn ? -1 : (an > bn ? 1 : 0);
        });
        return list;
    }

    function needsPsk(net) {
        if (!net || net.known || net.connected)
            return false;
        return net.security !== WifiSecurityType.Open && net.security !== WifiSecurityType.Unknown;
    }

    function networkStatus(net) {
        if (!net)
            return "";
        if (net.state === ConnectionState.Connecting || net.stateChanging)
            return "connecting…";
        if (net.state === ConnectionState.Disconnecting)
            return "disconnecting…";
        if (net.connected)
            return "connected";
        if (net.known)
            return "saved";
        if (net.security === WifiSecurityType.Open)
            return "open";
        return "secured";
    }

    function signalIcon(net) {
        const s = net ? (net.signalStrength || 0) : 0;
        if (s >= 0.8)
            return "network-wireless-signal-excellent-symbolic";
        if (s >= 0.55)
            return "network-wireless-signal-good-symbolic";
        if (s >= 0.3)
            return "network-wireless-signal-ok-symbolic";
        if (s > 0)
            return "network-wireless-signal-weak-symbolic";
        return "network-wireless-signal-none-symbolic";
    }

    function toggleNetwork(net) {
        if (!net)
            return;
        if (net.connected) {
            net.disconnect();
            root.pskTarget = null;
            return;
        }
        if (net.known || net.security === WifiSecurityType.Open) {
            root.pskTarget = null;
            net.connect();
            return;
        }
        if (root.needsPsk(net)) {
            root.pskTarget = root.pskTarget === net ? null : net;
            return;
        }
        root.pskTarget = null;
        net.connect();
    }

    function submitPsk(net, psk) {
        if (!net || !psk)
            return;
        net.connectWithPsk(psk);
        root.pskTarget = null;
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
                    text: "WiFi"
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
                    enabled: Networking.wifiHardwareEnabled
                    onClicked: Networking.wifiEnabled = !Networking.wifiEnabled

                    Rectangle {
                        anchors.fill: parent
                        radius: Math.max(4, Theme.radius - 4)
                        color: powerBtn.containsMouse ? Theme.selectBg : "transparent"
                        border.width: powerBtn.containsMouse ? Math.max(1, Math.round(Theme.borderWidth * 0.75)) : 0
                        border.color: Theme.panelBorder
                        opacity: powerBtn.enabled ? 1 : 0.45
                    }

                    Text {
                        id: powerLabel
                        anchors.centerIn: parent
                        text: Networking.wifiEnabled ? "󰤨 On" : "󰖪 Off"
                        color: !powerBtn.enabled ? Theme.muted : (powerBtn.containsMouse ? Theme.text : Theme.muted)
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
                    enabled: !!(root.wifiDevice && Networking.wifiEnabled)
                    onClicked: {
                        if (root.wifiDevice)
                            root.wifiDevice.scannerEnabled = !root.wifiDevice.scannerEnabled;
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: Math.max(4, Theme.radius - 4)
                        color: scanBtn.containsMouse || (root.wifiDevice && root.wifiDevice.scannerEnabled) ? Theme.selectBg : "transparent"
                        border.width: scanBtn.containsMouse ? Math.max(1, Math.round(Theme.borderWidth * 0.75)) : 0
                        border.color: Theme.panelBorder
                        opacity: scanBtn.enabled ? 1 : 0.45
                    }

                    Text {
                        id: scanLabel
                        anchors.centerIn: parent
                        text: root.wifiDevice && root.wifiDevice.scannerEnabled ? "󰐰 Stop" : "󰍉 Scan"
                        color: !scanBtn.enabled ? Theme.muted : (scanBtn.containsMouse || (root.wifiDevice && root.wifiDevice.scannerEnabled) ? Theme.text : Theme.muted)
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

            // Network list
            Flickable {
                id: flick
                width: parent.width
                height: Math.min(Math.max(netCol.implicitHeight, Theme.menuRowHeight), root.listMaxHeight)
                contentHeight: netCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                flickableDirection: Flickable.VerticalFlick

                Column {
                    id: netCol
                    width: flick.width
                    spacing: Theme.menuPad

                    Text {
                        visible: !root.wifiDevice
                        width: parent.width
                        text: "WiFi unavailable"
                        color: Theme.muted
                        font.family: Theme.fontFamily
                        font.pointSize: Theme.menuFontPointSize
                        font.bold: true
                        leftPadding: Theme.menuPad / 2
                        topPadding: Theme.menuPad / 2
                        bottomPadding: Theme.menuPad / 2
                    }

                    Text {
                        visible: !!(root.wifiDevice && !Networking.wifiEnabled)
                        width: parent.width
                        text: "WiFi is off"
                        color: Theme.muted
                        font.family: Theme.fontFamily
                        font.pointSize: Theme.menuFontPointSize
                        font.bold: true
                        leftPadding: Theme.menuPad / 2
                        topPadding: Theme.menuPad / 2
                        bottomPadding: Theme.menuPad / 2
                    }

                    Text {
                        visible: !!(root.wifiOn && root.sortedNetworks.length === 0)
                        width: parent.width
                        text: root.wifiDevice && root.wifiDevice.scannerEnabled ? "Scanning…" : "No networks"
                        color: Theme.muted
                        font.family: Theme.fontFamily
                        font.pointSize: Theme.menuFontPointSize
                        font.bold: true
                        leftPadding: Theme.menuPad / 2
                        topPadding: Theme.menuPad / 2
                        bottomPadding: Theme.menuPad / 2
                    }

                    Repeater {
                        id: listRepeater
                        model: root.wifiOn ? root.sortedNetworks : []

                        Column {
                            id: rowWrap
                            required property var modelData
                            required property int index
                            width: netCol.width
                            spacing: Theme.menuPad / 2

                            readonly property bool showPsk: root.pskTarget === modelData
                            readonly property bool keyFocused: root.focusIndex === index
                            readonly property bool showRing: keyFocused || root.hoverIndex === index

                            MouseArea {
                                id: row
                                width: parent.width
                                height: Theme.menuRowHeight * 1.75
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onEntered: root.hoverIndex = index
                                onExited: {
                                    if (root.hoverIndex === index)
                                        root.hoverIndex = -1;
                                }
                                onClicked: event => {
                                    root.focusIndex = index;
                                    if (event.button === Qt.RightButton) {
                                        if (modelData.known)
                                            modelData.forget();
                                        root.pskTarget = null;
                                        return;
                                    }
                                    root.toggleNetwork(modelData);
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    anchors.leftMargin: 2
                                    anchors.rightMargin: 2
                                    radius: Math.max(4, Theme.radius - 4)
                                    color: rowWrap.showPsk ? Theme.selectBg : "transparent"
                                    border.width: rowWrap.showRing || rowWrap.showPsk ? Math.max(Theme.borderWidth + 1, Math.round(Theme.borderWidth * 1.5)) : 0
                                    border.color: rowWrap.showRing || rowWrap.showPsk ? Theme.text : "transparent"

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
                                        candidates: Theme.iconCandidates(root.signalIcon(modelData))
                                    }

                                    Column {
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignVCenter
                                        spacing: 2

                                        Text {
                                            width: parent.width
                                            text: modelData.name || "Hidden network"
                                            elide: Text.ElideRight
                                            color: Theme.text
                                            font.family: Theme.fontFamily
                                            font.pointSize: Theme.menuFontPointSize
                                            font.bold: true
                                        }

                                        Text {
                                            width: parent.width
                                            text: {
                                                let s = root.networkStatus(modelData);
                                                const pct = Math.round((modelData.signalStrength || 0) * 100);
                                                s += " · " + pct + "%";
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
                                        visible: modelData.security !== WifiSecurityType.Open
                                        Layout.alignment: Qt.AlignVCenter
                                        text: "󰌾"
                                        color: Theme.muted
                                        font.family: Theme.fontFamily
                                        font.pointSize: Theme.menuFontPointSize
                                        font.bold: true
                                    }

                                    Text {
                                        visible: modelData.connected || modelData.state === ConnectionState.Connecting
                                        Layout.alignment: Qt.AlignVCenter
                                        text: modelData.connected ? "󰤨" : "…"
                                        color: Theme.text
                                        font.family: Theme.fontFamily
                                        font.pointSize: Theme.menuFontPointSize
                                        font.bold: true
                                    }
                                }
                            }

                            // Inline PSK for unknown secured networks
                            RowLayout {
                                visible: rowWrap.showPsk
                                width: parent.width
                                height: visible ? Theme.menuRowHeight * 1.35 : 0
                                spacing: Theme.menuPad

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: Theme.menuRowHeight
                                    Layout.leftMargin: Theme.menuPad / 2
                                    radius: Math.max(4, Theme.radius - 4)
                                    color: Theme.selectBg
                                    border.width: pskField.activeFocus ? Math.max(1, Math.round(Theme.borderWidth * 0.75)) : 0
                                    border.color: Theme.panelBorder

                                    TextField {
                                        id: pskField
                                        anchors.fill: parent
                                        anchors.leftMargin: Theme.menuPad
                                        anchors.rightMargin: Theme.menuPad
                                        color: Theme.text
                                        placeholderText: "Password"
                                        placeholderTextColor: Theme.muted
                                        font.family: Theme.fontFamily
                                        font.pointSize: Theme.menuFontPointSize
                                        font.bold: true
                                        echoMode: TextInput.Password
                                        background: null
                                        selectByMouse: true
                                        onVisibleChanged: {
                                            if (visible) {
                                                text = "";
                                                forceActiveFocus();
                                            }
                                        }
                                        Keys.onReturnPressed: root.submitPsk(modelData, text)
                                        Keys.onEnterPressed: root.submitPsk(modelData, text)
                                        Keys.onEscapePressed: root.pskTarget = null
                                    }
                                }

                                MouseArea {
                                    id: joinBtn
                                    Layout.preferredWidth: joinLabel.implicitWidth + Theme.menuPad * 2
                                    Layout.preferredHeight: Theme.menuRowHeight
                                    Layout.rightMargin: Theme.menuPad / 2
                                    cursorShape: Qt.PointingHandCursor
                                    hoverEnabled: true
                                    enabled: pskField.text.length > 0
                                    onClicked: root.submitPsk(modelData, pskField.text)

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: Math.max(4, Theme.radius - 4)
                                        color: joinBtn.containsMouse ? Theme.selectBg : "transparent"
                                        border.width: joinBtn.containsMouse ? Math.max(1, Math.round(Theme.borderWidth * 0.75)) : 0
                                        border.color: Theme.panelBorder
                                        opacity: joinBtn.enabled ? 1 : 0.45
                                    }

                                    Text {
                                        id: joinLabel
                                        anchors.centerIn: parent
                                        text: "Join"
                                        color: joinBtn.enabled && joinBtn.containsMouse ? Theme.text : Theme.muted
                                        font.family: Theme.fontFamily
                                        font.pointSize: Theme.menuFontPointSize
                                        font.bold: true
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Scanning indicator
            Item {
                id: scanDots
                visible: !!(root.wifiDevice && root.wifiDevice.scannerEnabled)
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
