pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    property bool open: false
    property string focusedOutput: ""
    property int selectedIndex: 0

    readonly property string wallDir: Quickshell.env("HOME") + "/Pictures/Wallpapers"
    readonly property string thumbDir: Quickshell.env("HOME") + "/.cache/waywe-thumbnails"
    readonly property int count: items.count

    ListModel {
        id: items
    }

    readonly property var model: items

    property var thumbQueue: []
    property bool thumbBusy: false

    function toggle() {
        if (root.open)
            root.close();
        else
            root.openPicker();
    }

    function openPicker() {
        if (focusProbe.running)
            focusProbe.running = false;
        focusProbe.running = true;
    }

    function close() {
        root.open = false;
        thumbQueue = [];
        thumbBusy = false;
        if (thumbProc.running)
            thumbProc.running = false;
    }

    function itemAt(index) {
        if (index < 0 || index >= items.count)
            return null;
        return items.get(index);
    }

    function wallpaperPaths() {
        const paths = [];
        for (let i = 0; i < items.count; i++) {
            const it = items.get(i);
            if (it && !it.isRandom && it.path)
                paths.push(it.path);
        }
        return paths;
    }

    // Apply the path the card actually shows — never re-roll Random here.
    function resolvePath(index) {
        const item = root.itemAt(index);
        if (!item)
            return "";
        return item.path || "";
    }

    function pickRandomWallpaper() {
        const paths = root.wallpaperPaths();
        if (paths.length === 0)
            return null;
        const path = paths[Math.floor(Math.random() * paths.length)];
        for (let i = 0; i < items.count; i++) {
            const it = items.get(i);
            if (it && !it.isRandom && it.path === path)
                return it;
        }
        return {
            path: path,
            thumb: "",
            thumbUrl: "",
            hasThumb: false
        };
    }

    function setRandomPreview(entry) {
        if (items.count <= 0 || !items.get(0).isRandom)
            return;
        if (!entry || !entry.path)
            return;
        items.setProperty(0, "path", entry.path);
        items.setProperty(0, "thumb", entry.thumb || "");
        items.setProperty(0, "thumbUrl", entry.thumbUrl || (entry.thumb ? ("file://" + entry.thumb) : ""));
        items.setProperty(0, "hasThumb", !!entry.hasThumb);
        items.setProperty(0, "thumbGen", (items.get(0).thumbGen || 0) + 1);
        items.setProperty(0, "name", "~ Random ~");
    }

    function rerollRandomPreview() {
        root.setRandomPreview(root.pickRandomWallpaper());
    }

    function apply(index, allMonitors) {
        const path = root.resolvePath(index);
        if (!path)
            return;
        if (allMonitors) {
            Quickshell.execDetached(["waywe", "show", path]);
        } else {
            const mon = root.focusedOutput;
            if (mon)
                Quickshell.execDetached(["waywe", "show", path, "--monitor", mon]);
            else
                Quickshell.execDetached(["waywe", "show", path]);
        }
        root.close();
    }

    function applyRandomFocused() {
        root.rerollRandomPreview();
        for (let i = 0; i < items.count; i++) {
            if (items.get(i).isRandom) {
                root.selectedIndex = i;
                root.apply(i, false);
                return;
            }
        }
    }

    function moveSelection(delta) {
        if (items.count <= 0)
            return;
        const n = items.count;
        root.selectedIndex = ((root.selectedIndex + delta) % n + n) % n;
    }

    function scan() {
        if (listProc.running)
            listProc.running = false;
        listProc.running = true;
    }

    function enqueueMissingThumbs() {
        const q = [];
        for (let i = 0; i < items.count; i++) {
            const it = items.get(i);
            if (!it || it.isRandom || it.hasThumb || !it.path || !it.thumb)
                continue;
            q.push({
                path: it.path,
                thumb: it.thumb,
                index: i
            });
        }
        root.thumbQueue = q;
        root.pumpThumbs();
    }

    function pumpThumbs() {
        if (root.thumbBusy || root.thumbQueue.length === 0)
            return;
        const next = root.thumbQueue[0];
        root.thumbQueue = root.thumbQueue.slice(1);
        root.thumbBusy = true;
        thumbProc.wallpaperPath = next.path;
        thumbProc.thumbPath = next.thumb;
        thumbProc.itemIndex = next.index;
        thumbProc.running = true;
    }

    function markThumbReady(index, thumbPath) {
        if (index < 0 || index >= items.count)
            return;
        items.setProperty(index, "hasThumb", true);
        items.setProperty(index, "thumb", thumbPath);
        items.setProperty(index, "thumbUrl", "file://" + thumbPath);
        // Bump gen so delegates refresh even if URL string was identical.
        items.setProperty(index, "thumbGen", (items.get(index).thumbGen || 0) + 1);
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
                    console.warn("wallpapers focused-output parse failed:", e);
                }
                root.selectedIndex = 0;
                root.open = true;
                root.scan();
            }
        }
    }

    Process {
        id: listProc
        command: [
            "python3",
            "-c",
            "import os,json\n"
            + "home=os.environ['HOME']\n"
            + "wall=os.path.join(home,'Pictures/Wallpapers')\n"
            + "cache=os.path.join(home,'.cache/waywe-thumbnails')\n"
            + "os.makedirs(cache,exist_ok=True)\n"
            + "exts={'.jpg','.png','.mp4','.ww'}\n"
            + "out=[]\n"
            + "if os.path.isdir(wall):\n"
            + "  for name in sorted(os.listdir(wall)):\n"
            + "    path=os.path.join(wall,name)\n"
            + "    if not os.path.isfile(path): continue\n"
            + "    ext=os.path.splitext(name)[1]\n"
            + "    if ext not in exts: continue\n"
            // Prefer name.ext.png so foo.mp4 and foo.jpg do not share a thumb.
            + "    thumb=os.path.join(cache,name+'.png')\n"
            + "    legacy=os.path.join(cache,os.path.splitext(name)[0]+'.png')\n"
            + "    has=os.path.isfile(thumb)\n"
            + "    if not has and os.path.isfile(legacy):\n"
            + "      thumb=legacy; has=True\n"
            + "    out.append({'path':path,'thumb':thumb,'name':name,'isRandom':False,'hasThumb':has})\n"
            + "print(json.dumps(out))\n"
        ]
        running: false
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                let parsed = [];
                try {
                    parsed = JSON.parse(text);
                } catch (e) {
                    console.warn("wallpapers scan parse failed:", e);
                    parsed = [];
                }
                items.clear();
                let randomPick = null;
                if (parsed.length > 0) {
                    const withThumb = parsed.filter(p => p.hasThumb);
                    const pool = withThumb.length ? withThumb : parsed;
                    randomPick = pool[Math.floor(Math.random() * pool.length)];
                }
                // Random card stores the shown wallpaper path so apply matches the preview.
                items.append({
                    path: randomPick ? randomPick.path : "",
                    thumb: randomPick ? (randomPick.thumb || "") : "",
                    thumbUrl: randomPick && randomPick.hasThumb ? ("file://" + randomPick.thumb) : "",
                    name: "~ Random ~",
                    isRandom: true,
                    hasThumb: !!(randomPick && randomPick.hasThumb),
                    thumbGen: 0
                });
                for (let i = 0; i < parsed.length; i++) {
                    const p = parsed[i];
                    items.append({
                        path: p.path,
                        thumb: p.thumb,
                        thumbUrl: p.hasThumb ? ("file://" + p.thumb) : "",
                        name: p.name,
                        isRandom: false,
                        hasThumb: !!p.hasThumb,
                        thumbGen: 0
                    });
                }
                if (root.selectedIndex >= items.count)
                    root.selectedIndex = Math.max(0, items.count - 1);
                root.enqueueMissingThumbs();
            }
        }
    }

    Process {
        id: thumbProc
        property string wallpaperPath: ""
        property string thumbPath: ""
        property int itemIndex: -1
        command: ["waywe", "preview", wallpaperPath, "--out", thumbPath, "--width", "640", "--height", "360", "--time", "10s"]
        running: false
        onExited: exitCode => {
            if (exitCode === 0)
                root.markThumbReady(thumbProc.itemIndex, thumbProc.thumbPath);
            else
                console.warn("waywe preview failed for", thumbProc.wallpaperPath, "code", exitCode);
            root.thumbBusy = false;
            root.pumpThumbs();
        }
    }
}
