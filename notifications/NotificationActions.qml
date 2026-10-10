import QtQuick
import qs.bar

Item {
    id: root

    property var notification: null
    property real cardPad: Theme.menuPad
    property real actionHeight: Theme.menuRowHeight
    // -1 = none keyboard-focused
    property int focusedIndex: -1

    signal invoked

    // "default" / blank labels are body-click actions — not separate chips.
    readonly property var chipActions: {
        const raw = notification ? (notification.actions || []) : [];
        const out = [];
        for (let i = 0; i < raw.length; i++) {
            const a = raw[i];
            if (!a)
                continue;
            const id = String(a.identifier || "");
            const text = String(a.text || "").trim();
            if (id === "default" || text.length === 0)
                continue;
            out.push(a);
        }
        return out;
    }

    readonly property bool hasActions: chipActions.length > 0
    readonly property var actionModel: chipActions
    readonly property int actionCount: chipActions.length

    visible: hasActions
    implicitWidth: width
    implicitHeight: visible ? chips.implicitHeight : 0
    height: implicitHeight

    function runAction(action) {
        // Signal first — invoke may dismiss/destroy the notification immediately.
        root.invoked();
        try {
            action.invoke();
        } catch (e) {}
    }

    function invokeFocused() {
        if (focusedIndex < 0 || focusedIndex >= actionCount)
            return false;
        root.runAction(actionModel[focusedIndex]);
        return true;
    }

    Flow {
        id: chips
        width: parent.width
        spacing: Math.max(4, Math.round(root.cardPad * 0.5))
        topPadding: Math.max(4, Math.round(root.cardPad * 0.6))

        Repeater {
            model: root.actionModel

            MouseArea {
                id: chip
                required property var modelData
                required property int index
                readonly property bool keyFocused: root.focusedIndex === index

                implicitWidth: chipLabel.implicitWidth + root.cardPad * 2
                implicitHeight: root.actionHeight
                cursorShape: Qt.PointingHandCursor
                hoverEnabled: true
                onClicked: root.runAction(modelData)

                Rectangle {
                    anchors.fill: parent
                    radius: Math.max(4, Theme.radius - 4)
                    color: chip.keyFocused || chip.containsMouse ? Theme.selectBg : Qt.rgba(1, 1, 1, 0.06)
                    border.width: Math.max(1, Math.round(Theme.borderWidth * (chip.keyFocused ? 1.0 : 0.75)))
                    border.color: chip.keyFocused ? Theme.text : (chip.containsMouse ? Theme.panelBorder : Qt.rgba(1, 1, 1, 0.16))

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.animFast
                            easing.type: Easing.OutCubic
                        }
                    }
                    Behavior on border.color {
                        ColorAnimation {
                            duration: Theme.animFast
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                Text {
                    id: chipLabel
                    anchors.centerIn: parent
                    text: modelData.text || "Action"
                    color: chip.keyFocused || chip.containsMouse ? Theme.text : Theme.muted
                    font.family: Theme.fontFamily
                    font.pointSize: Theme.menuFontPointSize * 0.9
                    font.bold: true
                    scale: chip.pressed ? Theme.pressScale : 1.0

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
    }
}
