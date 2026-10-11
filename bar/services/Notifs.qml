pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

Item {
    id: root

    property bool dnd: false
    property bool centerOpen: false
    property string focusedOutput: ""
    // Live height of the open notification-center panel (0 when closed).
    property real centerPanelHeight: 0

    readonly property var notifications: server.trackedNotifications
    // Badge / center only count persistent (non-transient) notifications.
    readonly property int count: {
        const vals = server.trackedNotifications ? (server.trackedNotifications.values || []) : [];
        let n = 0;
        for (let i = 0; i < vals.length; i++) {
            if (vals[i] && !vals[i].transient)
                n++;
        }
        return n;
    }

    NotificationServer {
        id: server
        keepOnReload: true
        persistenceSupported: true
        bodySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true
        bodyImagesSupported: true
        actionsSupported: true
        actionIconsSupported: true
        imageSupported: true
        inlineReplySupported: false

        onNotification: notif => {
            // tracked=false dismisses immediately — keep alive for toasts, then
            // expire/dismiss when the floating toast goes away. Center filters
            // out transient so they never persist in the notification area.
            if (notif.transient && root.dnd)
                return;
            notif.tracked = true;
            if (!root.dnd)
                root.toastRequested(notif);
        }
    }

    signal toastRequested(var notification)

    function clearAll() {
        const vals = server.trackedNotifications ? (server.trackedNotifications.values || []) : [];
        const list = [];
        for (let i = 0; i < vals.length; i++)
            list.push(vals[i]);
        for (let i = 0; i < list.length; i++) {
            try {
                list[i].dismiss();
            } catch (e) {}
        }
    }

    function toggleDnd() {
        root.dnd = !root.dnd;
    }

    function closeCenter() {
        root.centerOpen = false;
    }

    function openCenter() {
        if (focusProbe.running)
            focusProbe.running = false;
        focusProbe.running = true;
    }

    function toggleCenter() {
        if (root.centerOpen)
            root.closeCenter();
        else
            root.openCenter();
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

    // Quickshell ActionInvoked does not emit ActivationToken (and GetCapabilities
    // omits activation-token). On niri/Wayland, apps like Telegram change chat
    // but never raise — focus the matching window ourselves via desktop-entry.
    function focusSender(desktop, appName) {
        // Keep reverse-DNS ids intact (org.telegram.desktop). Also try a
        // candidate with a literal ".desktop" file suffix stripped.
        desktop = String(desktop || "");
        appName = String(appName || "");
        if (!desktop && !appName)
            return;
        Quickshell.execDetached([
            "python3", "-c",
            "import json,subprocess,sys\n"
            + "desktop,app=sys.argv[1].lower(),sys.argv[2].lower()\n"
            + "wins=json.loads(subprocess.check_output(['niri','msg','-j','windows']))\n"
            + "cands=[]\n"
            + "if desktop:\n"
            + " cands.append(desktop)\n"
            + " if desktop.endswith('.desktop') and desktop.count('.')>=2:\n"
            + "  stripped=desktop[:-8]\n"
            + "  if stripped and stripped not in cands: cands.append(stripped)\n"
            + "picked=None\n"
            + "for w in wins:\n"
            + " aid=(w.get('app_id') or '').lower()\n"
            + " if not aid: continue\n"
            + " for c in cands:\n"
            + "  if c and (aid==c or c in aid or aid in c):\n"
            + "   picked=w; break\n"
            + " if picked: break\n"
            + "if not picked and app:\n"
            + " for w in wins:\n"
            + "  title=(w.get('title') or '').lower()\n"
            + "  if app and app in title:\n"
            + "   picked=w; break\n"
            + "if not picked: sys.exit(0)\n"
            + "subprocess.check_call(['niri','msg','action','focus-window','--id',str(picked['id'])])\n",
            desktop,
            appName
        ]);
    }

    // Invoke default action, raise sender on niri, close the center.
    function activateDefault(notif) {
        const action = root.defaultActionFor(notif);
        // Capture identity before invoke() — non-resident notifs are destroyed.
        const desktop = notif ? String(notif.desktopEntry || "") : "";
        const appName = notif ? String(notif.appName || "") : "";
        if (!action)
            return false;
        // Drop Exclusive keyboard grab before ActionInvoked + niri focus.
        root.closeCenter();
        try {
            action.invoke();
        } catch (e) {
            return false;
        }
        root.focusSender(desktop, appName);
        return true;
    }

    Process {
        id: focusProbe
        command: ["niri", "msg", "-j", "focused-output"]
        running: false
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    root.focusedOutput = JSON.parse(text).name;
                } catch (e) {
                    console.warn("notifs focused-output parse failed:", e);
                }
                root.centerOpen = true;
            }
        }
    }

    function timeoutMsFor(notif) {
        if (!notif)
            return 6000;
        const t = notif.expireTimeout;
        if (typeof t === "number" && t > 0)
            return Math.round(t * 1000);
        if (notif.urgency === NotificationUrgency.Critical)
            return 0;
        if (notif.urgency === NotificationUrgency.Low)
            return 3000;
        return 6000;
    }
}
