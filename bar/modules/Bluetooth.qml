import QtQuick
import Quickshell.Bluetooth
import qs.bar
import qs.bar.modules

Item {
    id: root
    implicitWidth: label.implicitWidth + Theme.modulePadH * 2
    implicitHeight: Theme.barHeight

    property string screenName: ""
    property var hostScreen: null
    readonly property bool menuOpen: popup.isOpen

    HoverHandler {
        id: hover
    }

    Behavior on implicitWidth {
        NumberAnimation {
            duration: Theme.animFast
            easing.type: Easing.OutCubic
        }
    }

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool powered: adapter && adapter.enabled
    readonly property int connectedCount: {
        const devices = Bluetooth.devices.values || [];
        let n = 0;
        for (let i = 0; i < devices.length; i++) {
            if (devices[i].connected)
                n++;
        }
        return n;
    }

    Connections {
        target: BarMenus
        function onBtGenChanged() {
            if (root.screenName && root.screenName !== BarMenus.focusedOutput)
                return;
            if (popup.isOpen)
                popup.close();
            else {
                BarMenus.setWifiOpen(false, root.screenName);
                popup.open();
            }
        }
    }

    Connections {
        target: popup
        function onIsOpenChanged() {
            BarMenus.setBtOpen(popup.isOpen, root.screenName);
        }
    }

    Connections {
        target: BarMenus
        function onWifiOpenChanged() {
            if (BarMenus.wifiOpen && popup.isOpen)
                popup.close();
        }
    }

    BarText {
        id: label
        anchors.centerIn: parent
        scale: (hover.hovered || root.menuOpen) ? Theme.hoverScale : 1.0
        text: {
            if (!root.powered)
                return "󰂲";
            if (root.connectedCount > 0)
                return "󰂱 " + root.connectedCount;
            return "󰂯";
        }
        color: root.powered ? Theme.text : Theme.muted
    }

    MouseArea {
        id: hit
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (popup.visible)
                popup.close();
            else
                popup.open();
        }
    }

    BluetoothPopup {
        id: popup
        screen: root.hostScreen
        anchorItem: hit
        screenName: root.screenName
    }
}
