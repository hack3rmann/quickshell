import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.bar
import qs.notifications

PanelWindow {
    id: root

    property bool opened: false
    // -1 = nothing keyboard-focused yet
    property int focusIndex: -1
    property int actionIndex: -1
    // Card under the pointer (temporary highlight; does not stick after leave).
    property int hoverIndex: -1

    signal closeRequested

    readonly property real panelWidth: Math.round(420 * Theme.uiScale / 1.5)
    readonly property real listMaxHeight: Math.round(420 * Theme.uiScale / 1.5)
    readonly property real stackTop: Theme.marginTop + Theme.barHeight + Theme.popupGap + Theme.menuPad
    readonly property int notifCount: notifList.length

    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }

    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    focusable: true
    visible: true

    WlrLayershell.namespace: "quickshell-notif-center"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // Blur/mask only while open. Binding-only — JS assign breaks blur after first close.
    property int blurGen: 0
    BackgroundEffect.blurRegion: {
        if (!root.opened)
            return null;
        void root.blurGen;
        return blurRegion;
    }
    mask: root.opened ? fullMask : emptyMask

    Region {
        id: emptyMask
    }

    Region {
        id: fullMask
        item: maskCover
    }

    Region {
        id: blurRegion
        item: panel
        radius: Theme.radius
    }

    Item {
        id: maskCover
        anchors.fill: parent
    }

    function requestClose() {
        root.closeRequested();
    }

    onOpenedChanged: {
        root.resetFocus();
        if (opened) {
            blurKick.restart();
            syncCenterHeight();
        } else {
            Notifs.centerPanelHeight = 0;
        }
    }

    onNotifCountChanged: root.clampFocus()

    function resetFocus() {
        root.focusIndex = -1;
        root.actionIndex = -1;
        root.hoverIndex = -1;
    }

    function clampFocus() {
        const n = root.notifCount;
        if (n <= 0) {
            root.resetFocus();
            return;
        }
        if (root.focusIndex >= n)
            root.focusIndex = n - 1;
        if (root.hoverIndex >= n)
            root.hoverIndex = -1;
        root.clampActionFocus();
    }

    // Prefer keyboard selection; fall back to the hovered card for mouse-driven H/L/X.
    function activeIndex() {
        if (root.focusIndex >= 0 && root.focusIndex < root.notifCount)
            return root.focusIndex;
        if (root.hoverIndex >= 0 && root.hoverIndex < root.notifCount)
            return root.hoverIndex;
        return -1;
    }

    function clampActionFocus() {
        const count = root.activeActionCount();
        if (count <= 0 || root.actionIndex >= count)
            root.actionIndex = -1;
    }

    function activeActionCount() {
        const idx = root.activeIndex();
        if (idx < 0)
            return 0;
        const n = root.notifList[idx];
        if (!n || !n.actions)
            return 0;
        // Match NotificationActions: skip default / blank-label body-click actions.
        const raw = n.actions;
        let count = 0;
        for (let i = 0; i < raw.length; i++) {
            const a = raw[i];
            if (!a)
                continue;
            const id = String(a.identifier || "");
            const text = String(a.text || "").trim();
            if (id === "default" || text.length === 0)
                continue;
            count++;
        }
        return count;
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
        const n = root.notifCount;
        if (n <= 0)
            return;
        if (root.focusIndex < 0)
            root.focusIndex = 0;
        else
            root.focusIndex = Math.min(n - 1, root.focusIndex + 1);
        root.actionIndex = -1;
        root.ensureIndexVisible(root.focusIndex);
    }

    function selectUp() {
        const n = root.notifCount;
        if (n <= 0)
            return;
        if (root.focusIndex < 0)
            root.focusIndex = n - 1;
        else
            root.focusIndex = Math.max(0, root.focusIndex - 1);
        root.actionIndex = -1;
        root.ensureIndexVisible(root.focusIndex);
    }

    function selectActionRight() {
        const count = root.activeActionCount();
        if (count <= 0)
            return;
        if (root.actionIndex < 0)
            root.actionIndex = 0;
        else
            root.actionIndex = Math.min(count - 1, root.actionIndex + 1);
    }

    function selectActionLeft() {
        const count = root.activeActionCount();
        if (count <= 0)
            return;
        if (root.actionIndex < 0)
            root.actionIndex = count - 1;
        else
            root.actionIndex = Math.max(0, root.actionIndex - 1);
    }

    // Space: activate the H/L-focused action chip (if any).
    function activateFocusedAction() {
        if (root.actionIndex < 0)
            return;
        const idx = root.activeIndex();
        if (idx < 0)
            return;
        const card = listRepeater.itemAt(idx);
        if (card && card.invokeFocusedAction)
            card.invokeFocusedAction();
    }

    function defaultActionFor(notif) {
        if (!notif || !notif.actions)
            return null;
        const raw = notif.actions;
        let blank = null;
        for (let i = 0; i < raw.length; i++) {
            const a = raw[i];
            if (!a)
                continue;
            if (String(a.identifier || "") === "default")
                return a;
            if (!blank && String(a.text || "").trim().length === 0)
                blank = a;
        }
        return blank;
    }

    // Enter/Return: same as left-clicking the card body (default action).
    // Invoke from the notification object directly so we don't depend on the
    // delegate surviving focus-release side effects.
    function activateFocused() {
        const idx = root.activeIndex();
        if (idx < 0)
            return;
        const notif = root.notifList[idx];
        const action = root.defaultActionFor(notif);
        if (!action)
            return;
        try {
            action.invoke();
        } catch (e) {}
        // Close UI only — do not dismiss before/with invoke (breaks Telegram).
        root.requestClose();
    }

    function dismissFocused() {
        const idx = root.activeIndex();
        if (idx < 0)
            return;
        const n = root.notifList[idx];
        if (!n)
            return;
        try {
            n.dismiss();
        } catch (e) {}
    }

    function syncCenterHeight() {
        Notifs.centerPanelHeight = panel.height;
    }

    Connections {
        target: panel
        function onHeightChanged() {
            if (root.opened)
                root.syncCenterHeight();
        }
    }

    Timer {
        id: blurKick
        interval: 16
        repeat: false
        onTriggered: {
            if (root.opened)
                root.blurGen++;
        }
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.opened
        onActivated: root.requestClose()
    }

    Shortcut {
        sequence: "D"
        enabled: root.opened
        onActivated: Notifs.toggleDnd()
    }

    Shortcut {
        sequence: "C"
        enabled: root.opened
        onActivated: Notifs.clearAll()
    }

    Shortcut {
        sequence: "J"
        enabled: root.opened
        onActivated: root.selectDown()
    }

    Shortcut {
        sequence: "K"
        enabled: root.opened
        onActivated: root.selectUp()
    }

    Shortcut {
        sequence: "L"
        enabled: root.opened
        onActivated: root.selectActionRight()
    }

    Shortcut {
        sequence: "H"
        enabled: root.opened
        onActivated: root.selectActionLeft()
    }

    Shortcut {
        sequence: "Return"
        enabled: root.opened
        onActivated: root.activateFocused()
    }

    Shortcut {
        sequence: "Enter"
        enabled: root.opened
        onActivated: root.activateFocused()
    }

    Shortcut {
        sequence: "Space"
        enabled: root.opened
        onActivated: root.activateFocusedAction()
    }

    Shortcut {
        sequence: "X"
        enabled: root.opened
        onActivated: root.dismissFocused()
    }

    readonly property var notifList: {
        const raw = Notifs.notifications ? (Notifs.notifications.values || []) : [];
        const list = [];
        for (let i = 0; i < raw.length; i++) {
            const n = raw[i];
            if (n && !n.transient)
                list.push(n);
        }
        list.reverse();
        return list;
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.opened
        visible: root.opened
        opacity: root.opened ? 1 : 0
        onClicked: root.requestClose()

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.animFast
                easing.type: Easing.OutCubic
            }
        }
    }

    Rectangle {
        id: panel
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: root.stackTop + (root.opened ? 0 : -20)

        implicitWidth: root.panelWidth
        implicitHeight: contentCol.implicitHeight + Theme.menuPad * 2
        width: implicitWidth
        height: implicitHeight
        radius: Theme.radius
        opacity: root.opened ? 1 : 0
        scale: root.opened ? 1 : 0.96
        transformOrigin: Item.Top
        clip: true
        color: Theme.panelBg
        border.width: Theme.borderWidth
        border.color: Theme.panelBorder
        // Keep hittable only while open.
        enabled: root.opened

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.animNormal
                easing.type: Easing.OutCubic
            }
        }
        Behavior on anchors.topMargin {
            NumberAnimation {
                duration: Theme.animNormal
                easing.type: Easing.OutCubic
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: Theme.animNormal
                easing.type: Easing.OutCubic
            }
        }
        Behavior on implicitHeight {
            NumberAnimation {
                duration: Theme.animNormal
                easing.type: Easing.OutCubic
            }
        }

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: contentCol
            x: Theme.menuPad
            y: Theme.menuPad
            width: root.panelWidth - Theme.menuPad * 2
            spacing: Theme.menuPad * 1.25

            RowLayout {
                width: parent.width
                height: Theme.menuRowHeight
                spacing: Theme.menuPad

                Text {
                    text: "Notifications"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pointSize: Theme.menuFontPointSize
                    font.bold: true
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    Layout.leftMargin: Theme.menuPad / 2
                }

                MouseArea {
                    id: dndBtn
                    Layout.preferredWidth: dndLabel.implicitWidth + Theme.menuPad * 2.5
                    Layout.preferredHeight: Theme.menuRowHeight
                    cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true
                    onClicked: Notifs.toggleDnd()

                    Rectangle {
                        anchors.fill: parent
                        radius: Math.max(4, Theme.radius - 4)
                        color: dndBtn.containsMouse || Notifs.dnd ? Theme.selectBg : "transparent"
                        border.width: dndBtn.containsMouse ? Math.max(1, Math.round(Theme.borderWidth * 0.75)) : 0
                        border.color: Theme.panelBorder

                        Behavior on color {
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

                    Text {
                        id: dndLabel
                        anchors.centerIn: parent
                        text: Notifs.dnd ? "󰂛 DND" : "󰂚 DND"
                        color: Notifs.dnd || dndBtn.containsMouse ? Theme.text : Theme.muted
                        font.family: Theme.fontFamily
                        font.pointSize: Theme.menuFontPointSize
                        font.bold: true
                        scale: dndBtn.pressed ? Theme.pressScale : 1.0

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.animFast
                                easing.type: Easing.OutCubic
                            }
                        }
                        Behavior on scale {
                            NumberAnimation {
                                duration: Theme.animFast
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }

                MouseArea {
                    id: clearBtn
                    Layout.preferredWidth: clearLabel.implicitWidth + Theme.menuPad * 2.5
                    Layout.preferredHeight: Theme.menuRowHeight
                    cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true
                    enabled: root.notifList.length > 0
                    onClicked: Notifs.clearAll()

                    Rectangle {
                        anchors.fill: parent
                        radius: Math.max(4, Theme.radius - 4)
                        color: clearBtn.containsMouse ? Theme.selectBg : "transparent"
                        border.width: clearBtn.containsMouse ? Math.max(1, Math.round(Theme.borderWidth * 0.75)) : 0
                        border.color: Theme.panelBorder
                        opacity: clearBtn.enabled ? 1 : 0.45

                        Behavior on color {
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
                        Behavior on opacity {
                            NumberAnimation {
                                duration: Theme.animFast
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    Text {
                        id: clearLabel
                        anchors.centerIn: parent
                        text: "Clear"
                        color: clearBtn.enabled && clearBtn.containsMouse ? Theme.text : Theme.muted
                        font.family: Theme.fontFamily
                        font.pointSize: Theme.menuFontPointSize
                        font.bold: true
                        scale: clearBtn.pressed ? Theme.pressScale : 1.0

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.animFast
                                easing.type: Easing.OutCubic
                            }
                        }
                        Behavior on scale {
                            NumberAnimation {
                                duration: Theme.animFast
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Qt.rgba(1, 1, 1, 0.25)
            }

            Flickable {
                id: flick
                width: parent.width
                height: Math.min(listCol.implicitHeight, root.listMaxHeight)
                contentHeight: listCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                flickableDirection: Flickable.VerticalFlick

                Behavior on height {
                    NumberAnimation {
                        duration: Theme.animPopup
                        easing.type: Easing.OutCubic
                    }
                }

                Column {
                    id: listCol
                    width: flick.width
                    spacing: Theme.menuPad

                    Text {
                        visible: root.notifList.length === 0
                        width: parent.width
                        opacity: visible ? 1 : 0
                        text: "No notifications"
                        color: Theme.muted
                        font.family: Theme.fontFamily
                        font.pointSize: Theme.menuFontPointSize
                        font.bold: true
                        leftPadding: Theme.menuPad / 2
                        topPadding: Theme.menuPad / 2
                        bottomPadding: Theme.menuPad / 2

                        Behavior on opacity {
                            NumberAnimation {
                                duration: Theme.animFast
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    Repeater {
                        id: listRepeater
                        model: root.notifList

                        NotificationCard {
                            required property var modelData
                            required property int index
                            width: listCol.width
                            notification: modelData
                            compact: false
                            focused: root.focusIndex === index
                            focusedActionIndex: root.activeIndex() === index ? root.actionIndex : -1
                            onHoverEntered: root.hoverIndex = index
                            onHoverExited: {
                                if (root.hoverIndex === index)
                                    root.hoverIndex = -1;
                            }
                            onDismissRequested: {
                                try {
                                    modelData.dismiss();
                                } catch (e) {}
                            }
                            // After ActionInvoked: just close the center. The client
                            // (e.g. Telegram) removes the notif; dismissing here races
                            // ActionInvoked and becomes a silent close.
                            onCloseRequested: root.requestClose()
                        }
                    }
                }
            }
        }
    }
}
