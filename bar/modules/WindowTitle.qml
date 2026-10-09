import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import qs.bar

Item {
    id: root
    property real maxWidth: Number.POSITIVE_INFINITY

    readonly property bool hasTitle: !!(Niri.focusedTitle || Niri.focusedAppId)
    readonly property bool hasTray: SystemTray.items.values.length > 0
    // Hover can stick true across popup grab — latch it ourselves and drop on menu close.
    property bool pointerInTitle: false
    property int menuOpen: 0
    readonly property bool revealTray: hasTray && (menuOpen > 0 || pointerInTitle)

    readonly property string titleText: TitleRewrite.rewrite(Niri.focusedAppId, Niri.focusedTitle)

    // Measure full text separately — label.implicitWidth with ElideRight+width set
    // feedback-loops and can lock short titles (e.g. Cyrillic "Катя") as "Ка...".
    TextMetrics {
        id: titleMetrics
        font.family: Theme.fontFamily
        font.pointSize: Theme.fontPointSize
        font.hintingPreference: Font.PreferNoHinting
        font.kerning: false
        font.bold: true
        text: root.titleText
    }

    readonly property real titleNatural: Math.ceil(titleMetrics.advanceWidth) + Theme.modulePadH * 2
    readonly property real trayNatural: trayRow.implicitWidth + (trayRow.implicitWidth > 0 ? Theme.spacing : 0)
    readonly property real combinedNatural: (revealTray ? trayNatural : 0) + (hasTitle ? titleNatural : 0)

    implicitWidth: {
        if (!Number.isFinite(root.maxWidth))
            return root.combinedNatural;
        return Math.min(root.maxWidth, Math.max(root.combinedNatural, hasTitle || hasTray ? Theme.barHeight : 0));
    }
    implicitHeight: Theme.barHeight
    clip: true
    opacity: (hasTitle || hasTray) ? 1 : 0
    visible: opacity > 0.01

    HoverHandler {
        id: hover
        onHoveredChanged: {
            if (hovered)
                root.pointerInTitle = true;
            else
                root.pointerInTitle = false;
        }
    }

    onMenuOpenChanged: {
        // After the last tray menu closes, require a fresh hover enter.
        // HoverHandler often stays hovered after the popup steals the pointer.
        if (menuOpen <= 0)
            root.pointerInTitle = false;
    }

    Behavior on implicitWidth {
        NumberAnimation {
            duration: Theme.animNormal
            easing.type: Easing.OutCubic
        }
    }
    Behavior on opacity {
        NumberAnimation {
            duration: Theme.animFast
            easing.type: Easing.OutCubic
        }
    }

    onTitleTextChanged: {
        if (!root.hasTitle)
            return;
        label.opacity = 0.25;
        label.opacity = 1;
    }

    Row {
        id: row
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        height: Theme.barHeight
        spacing: 0

        // Tray slides open left → right beside the title.
        Item {
            id: traySlot
            height: Theme.barHeight
            width: root.revealTray ? root.trayNatural : 0
            clip: true

            Behavior on width {
                NumberAnimation {
                    duration: Theme.animNormal
                    easing.type: Easing.OutCubic
                }
            }

            Row {
                id: trayRow
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.spacing
                height: Theme.barHeight

                Repeater {
                    model: SystemTray.items

                    MouseArea {
                        id: trayItem
                        required property var modelData
                        width: Theme.barHeight
                        height: Theme.barHeight
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                        ResolvedIcon {
                            id: trayIcon
                            anchors.centerIn: parent
                            candidates: Theme.iconCandidates(trayItem.modelData.icon)
                            implicitSize: Math.round(Theme.barHeight * 0.85)
                            opacity: trayItem.containsMouse ? 1 : 0.85
                            scale: trayItem.pressed ? Theme.pressScale : (trayItem.containsMouse ? Theme.hoverScale : 1.0)

                            Behavior on opacity {
                                NumberAnimation {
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

                        onClicked: event => {
                            if (event.button === Qt.MiddleButton) {
                                modelData.secondaryActivate();
                                return;
                            }
                            if (event.button === Qt.LeftButton && !modelData.onlyMenu) {
                                modelData.activate();
                                return;
                            }
                            if (modelData.hasMenu)
                                trayMenu.open();
                        }

                        onWheel: event => {
                            modelData.scroll(event.angleDelta.y, false);
                        }

                        TrayMenu {
                            id: trayMenu
                            menu: trayItem.modelData.menu
                            anchorItem: trayItem
                            onIsOpenChanged: {
                                if (isOpen)
                                    root.menuOpen++;
                                else
                                    root.menuOpen = Math.max(0, root.menuOpen - 1);
                            }
                        }
                    }
                }
            }
        }

        Item {
            id: titleSlot
            height: Theme.barHeight
            readonly property real remaining: {
                if (!Number.isFinite(root.maxWidth))
                    return root.titleNatural;
                return Math.max(0, root.maxWidth - traySlot.width);
            }
            readonly property bool needsElide: root.hasTitle && root.titleNatural > remaining + 0.5
            width: {
                if (!root.hasTitle)
                    return 0;
                return Math.min(root.titleNatural, remaining);
            }
            clip: true

            Behavior on width {
                NumberAnimation {
                    duration: Theme.animNormal
                    easing.type: Easing.OutCubic
                }
            }

            BarText {
                id: label
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: Theme.modulePadH
                // Only constrain width when eliding — otherwise implicit size wins
                // and Qt won't ellipsize a string that fully fits.
                width: titleSlot.needsElide ? Math.max(0, parent.width - Theme.modulePadH * 2) : undefined
                horizontalAlignment: Text.AlignLeft
                elide: titleSlot.needsElide ? Text.ElideRight : Text.ElideNone
                text: root.titleText
                color: Theme.text
            }
        }
    }
}
