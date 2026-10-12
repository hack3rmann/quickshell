import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.bar
import qs.bar.modules

Rectangle {
    id: root

    property var notification: null
    property bool compact: false
    property bool focused: false
    property int focusedActionIndex: -1
    signal dismissRequested
    signal closeRequested
    signal hoverEntered
    signal hoverExited

    readonly property real cardPad: compact ? Math.max(6, Math.round(Theme.menuPad * 0.7)) : Theme.menuPad
    readonly property real iconSize: Math.round((compact ? 18 : 24) * Theme.uiScale / 1.5)
    readonly property real closeSize: Math.round((compact ? 20 : 24) * Theme.uiScale / 1.5)
    readonly property real actionHeight: compact ? Math.round(22 * Theme.uiScale / 1.5) : Theme.menuRowHeight
    readonly property bool hasActions: actions.hasActions
    readonly property int actionCount: actions.actionCount
    // Freedesktop "default" / blank-label action — invoke by clicking the card body.
    readonly property var defaultAction: {
        const raw = notification ? (notification.actions || []) : [];
        let fallback = null;
        for (let i = 0; i < raw.length; i++) {
            const a = raw[i];
            if (!a)
                continue;
            const id = String(a.identifier || "");
            const text = String(a.text || "").trim();
            if (id === "default")
                return a;
            if (!fallback && text.length === 0)
                fallback = a;
        }
        return fallback;
    }
    readonly property bool bodyClickable: !!defaultAction
    // Center ring while hovered or keyboard-selected; clears when neither.
    readonly property bool showFocusRing: !compact && (focused || hover.hovered)

    radius: Theme.radius
    color: Theme.panelBg
    // Toasts always have a border; center cards only when focused/hovered.
    border.width: {
        if (compact)
            return Theme.borderWidth;
        if (root.showFocusRing)
            return Math.max(Theme.borderWidth + 1, Math.round(Theme.borderWidth * 1.5));
        return 0;
    }
    border.color: {
        if (compact)
            return Theme.panelBorder;
        if (root.showFocusRing)
            return Theme.text;
        return "transparent";
    }
    clip: true
    // Hover scale only on compact toasts; center cards stay put so borders aren't cropped.
    scale: compact && toastHover.hovered ? 1.015 : 1.0
    transformOrigin: Item.Center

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

    implicitWidth: Math.round(360 * Theme.uiScale / 1.5)
    implicitHeight: content.implicitHeight + cardPad * 2
    height: implicitHeight

    Behavior on scale {
        NumberAnimation {
            duration: Theme.animFast
            easing.type: Easing.OutCubic
        }
    }

    HoverHandler {
        id: hover
        enabled: !root.compact
        onHoveredChanged: {
            if (hovered)
                root.hoverEntered();
            else
                root.hoverExited();
        }
    }

    // Toasts still track hover for scale/fill and to pause auto-hide.
    readonly property bool toastHovered: root.compact && toastHover.hovered

    HoverHandler {
        id: toastHover
        enabled: root.compact
    }

    // Fill wash only on toast hover — center uses the border ring.
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        color: Theme.selectBg
        opacity: root.compact && toastHover.hovered ? 1 : 0
        z: -1

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.animFast
                easing.type: Easing.OutCubic
            }
        }
    }

    TapHandler {
        enabled: root.bodyClickable
        acceptedButtons: Qt.LeftButton
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: root.invokeDefaultAction()
    }

    function invokeDefaultAction() {
        if (!root.notification || !root.defaultAction)
            return false;
        // Shared path: ActionInvoked + niri focus-window (QS has no ActivationToken).
        const ok = Notifs.activateDefault(root.notification);
        if (ok && root.compact)
            root.closeRequested();
        return ok;
    }

    function iconCandidates() {
        const n = root.notification;
        if (!n)
            return [];
        if (n.image)
            return Theme.iconCandidates(n.image);
        if (n.appIcon)
            return Theme.iconCandidates(n.appIcon);
        if (n.desktopEntry)
            return Theme.iconCandidates(n.desktopEntry);
        return Theme.iconCandidates("preferences-system-notifications-symbolic");
    }

    // Notifications often ship HTML entities even when we strip tags for PlainText.
    function decodeEntities(s) {
        let t = String(s || "");
        t = t.replace(/&nbsp;/g, " ");
        t = t.replace(/&quot;/g, "\"");
        t = t.replace(/&apos;/g, "'");
        t = t.replace(/&#39;/g, "'");
        t = t.replace(/&lt;/g, "<");
        t = t.replace(/&gt;/g, ">");
        t = t.replace(/&#x([0-9a-fA-F]+);/g, (_, h) => String.fromCodePoint(parseInt(h, 16)));
        t = t.replace(/&#([0-9]+);/g, (_, d) => String.fromCodePoint(parseInt(d, 10)));
        t = t.replace(/&amp;/g, "&");
        return t;
    }

    function plainNotifText(s, stripTags) {
        let t = String(s || "");
        if (stripTags)
            t = t.replace(/<[^>]+>/g, "");
        return root.decodeEntities(t);
    }

    Column {
        id: content
        x: root.cardPad
        y: root.cardPad
        width: parent.width - root.cardPad * 2
        spacing: Math.max(2, Math.round(root.cardPad * 0.4))

        RowLayout {
            width: parent.width
            spacing: Theme.menuIconGap
            implicitHeight: Math.max(root.iconSize, textCol.implicitHeight, root.closeSize)

            ResolvedIcon {
                Layout.preferredWidth: root.iconSize
                Layout.preferredHeight: root.iconSize
                Layout.maximumWidth: root.iconSize
                Layout.maximumHeight: root.iconSize
                Layout.alignment: Qt.AlignTop
                implicitSize: root.iconSize
                candidates: root.iconCandidates()
            }

            Column {
                id: textCol
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 1

                Text {
                    width: parent.width
                    visible: text.length > 0
                    height: visible ? implicitHeight : 0
                    text: root.notification ? (root.notification.appName || "") : ""
                    elide: Text.ElideRight
                    color: Theme.muted
                    font.family: Theme.fontFamily
                    font.pointSize: Theme.menuFontPointSize * 0.8
                    font.bold: true
                }

                Text {
                    width: parent.width
                    visible: text.length > 0
                    height: visible ? implicitHeight : 0
                    text: root.plainNotifText(root.notification ? root.notification.summary : "", false)
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pointSize: Theme.menuFontPointSize * (compact ? 0.95 : 1.0)
                    font.bold: true
                }

                Text {
                    visible: !!(root.notification && root.notification.body)
                    height: visible ? implicitHeight : 0
                    width: parent.width
                    text: root.plainNotifText(root.notification ? root.notification.body : "", true)
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: compact ? 3 : 5
                    elide: Text.ElideRight
                    color: Theme.muted
                    font.family: Theme.fontFamily
                    font.pointSize: Theme.menuFontPointSize * 0.85
                    font.bold: true
                }
            }

            MouseArea {
                id: closeBtn
                Layout.preferredWidth: root.closeSize
                Layout.preferredHeight: root.closeSize
                Layout.maximumWidth: root.closeSize
                Layout.maximumHeight: root.closeSize
                Layout.alignment: Qt.AlignTop
                cursorShape: Qt.PointingHandCursor
                hoverEnabled: true
                onClicked: root.dismissRequested()

                Text {
                    anchors.centerIn: parent
                    text: "󰅖"
                    color: closeBtn.containsMouse ? Theme.text : Theme.muted
                    font.family: Theme.fontFamily
                    font.pointSize: Theme.menuFontPointSize * (compact ? 0.9 : 1.0)
                    font.bold: true
                    scale: closeBtn.pressed ? Theme.pressScale : (closeBtn.containsMouse ? Theme.hoverScale : 1.0)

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

        NotificationActions {
            id: actions
            visible: root.hasActions
            width: parent.width
            height: visible ? implicitHeight : 0
            notification: root.notification
            cardPad: root.cardPad
            actionHeight: root.actionHeight
            focusedIndex: root.focusedActionIndex
            onInvoked: root.closeRequested()
        }
    }

    function invokeFocusedAction() {
        if (actions.invokeFocused())
            return true;
        return root.invokeDefaultAction();
    }
}
