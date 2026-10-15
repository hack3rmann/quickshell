pragma Singleton
import QtQuick
import QtQml
import Quickshell
import Quickshell.Io

Item {
    id: root

    property bool open: false
    property bool modelReady: false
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
    // Live thumb URLs outside ListModel — setProperty on the model makes PathView jump.
    property var thumbMap: ({})
    property int thumbsGen: 0
    // Parallel waywe preview workers (4× prior 640×360 → 2560×1440).
    readonly property int thumbWidth: 2560
    readonly property int thumbHeight: 1440
    readonly property int thumbWorkers: 8

    function toggle() {
        if (root.open)
            root.close();
        else
            root.openPicker();
    }

    function openPicker() {
        root.modelReady = false;
        if (focusProbe.running)
            focusProbe.running = false;
        focusProbe.running = true;
    }

    function close() {
        root.open = false;
        root.modelReady = false;
        thumbQueue = [];
        root.stopThumbWorkers();
    }

    function stopThumbWorkers() {
        for (let i = 0; i < thumbPool.count; i++) {
            const proc = thumbPool.objectAt(i);
            if (!proc)
                continue;
            proc.busy = false;
            if (proc.running)
                proc.running = false;
        }
    }

    function thumbUrlFor(path, fallback) {
        void root.thumbsGen;
        if (path && root.thumbMap[path])
            return root.thumbMap[path];
        return fallback || "";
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
        const url = entry.thumbUrl || (entry.thumb ? ("file://" + entry.thumb) : root.thumbUrlFor(entry.path, ""));
        items.setProperty(0, "path", entry.path);
        items.setProperty(0, "thumb", entry.thumb || "");
        items.setProperty(0, "thumbUrl", url);
        items.setProperty(0, "hasThumb", !!(entry.hasThumb || url));
        items.setProperty(0, "name", "~ Random ~");
    }

    function rerollRandomPreview() {
        root.setRandomPreview(root.pickRandomWallpaper());
    }

    readonly property string wallustScript: Quickshell.env("HOME") + "/dotfiles/scripts/perl/WallustWallpaper.pm"

    // Only return a still path that should already exist on disk (never the pending .2560 target).
    function paletteStillFor(index) {
        const item = root.itemAt(index);
        if (!item || !item.path)
            return "";
        const mapped = root.thumbUrlFor(item.path, "");
        if (mapped)
            return mapped.replace(/^file:\/\//, "");
        if (item.thumbUrl)
            return String(item.thumbUrl).replace(/^file:\/\//, "");
        return "";
    }

    function apply(index, allMonitors) {
        const path = root.resolvePath(index);
        if (!path)
            return;
        if (allMonitors) {
            Quickshell.execDetached(["waywe", "show", path, "--dont-wait"]);
        } else {
            const mon = root.focusedOutput;
            if (mon)
                Quickshell.execDetached(["waywe", "show", path, "--monitor", mon, "--dont-wait"]);
            else
                Quickshell.execDetached(["waywe", "show", path, "--dont-wait"]);
        }
        // Regenerate theme colors from the picker thumbnail; script falls back if missing.
        const still = root.paletteStillFor(index);
        if (still)
            Quickshell.execDetached([root.wallustScript, path, still]);
        else
            Quickshell.execDetached([root.wallustScript, path]);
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
        if (root.thumbQueue.length === 0)
            return;
        for (let w = 0; w < thumbPool.count; w++) {
            if (root.thumbQueue.length === 0)
                return;
            const proc = thumbPool.objectAt(w);
            if (!proc || proc.busy || proc.running)
                continue;
            const next = root.thumbQueue[0];
            root.thumbQueue = root.thumbQueue.slice(1);
            proc.wallpaperPath = next.path;
            proc.thumbPath = next.thumb;
            proc.itemIndex = next.index;
            proc.busy = true;
            proc.running = true;
        }
    }

    function markThumbReady(index, thumbPath) {
        if (index < 0 || index >= items.count)
            return;
        const it = items.get(index);
        // Never mutate the Random row — its preview is fixed for this open.
        if (!it || it.isRandom || !it.path)
            return;
        const url = "file://" + thumbPath;
        const map = Object.assign({}, root.thumbMap);
        map[it.path] = url;
        root.thumbMap = map;
        root.thumbsGen++;
    }

    Instantiator {
        id: thumbPool
        model: root.thumbWorkers
        asynchronous: false
        onObjectAdded: (index, object) => root.pumpThumbs()
        delegate: Process {
            property bool busy: false
            property string wallpaperPath: ""
            property string thumbPath: ""
            property int itemIndex: -1
            command: [
                "waywe",
                "preview",
                wallpaperPath,
                "--out",
                thumbPath,
                "--width",
                String(root.thumbWidth),
                "--height",
                String(root.thumbHeight),
                "--time",
                "10s"
            ]
            running: false
            onExited: exitCode => {
                const path = thumbPath;
                const idx = itemIndex;
                busy = false;
                if (exitCode === 0)
                    root.markThumbReady(idx, path);
                else
                    console.warn("waywe preview failed for", wallpaperPath, "code", exitCode);
                root.pumpThumbs();
            }
        }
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
                // Scan first; open only once the model is ready (avoids PathView jump).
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
            // 2560px cache key (4× former 640 previews). Fall back to older thumbs for display
            // while a high-res preview is queued.
            + "    thumb=os.path.join(cache,name+'.2560.png')\n"
            + "    legacy=os.path.join(cache,name+'.png')\n"
            + "    legacy2=os.path.join(cache,os.path.splitext(name)[0]+'.png')\n"
            + "    has=os.path.isfile(thumb)\n"
            + "    display=thumb if has else (legacy if os.path.isfile(legacy) else (legacy2 if os.path.isfile(legacy2) else thumb))\n"
            + "    out.append({'path':path,'thumb':thumb,'display':display,'name':name,'isRandom':False,'hasThumb':has,'hasDisplay':os.path.isfile(display)})\n"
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
                const map = {};
                items.clear();
                let randomPick = null;
                if (parsed.length > 0) {
                    const withDisplay = parsed.filter(p => p.hasDisplay);
                    const pool = withDisplay.length ? withDisplay : parsed;
                    randomPick = pool[Math.floor(Math.random() * pool.length)];
                }
                // Random card stores the shown wallpaper path so apply matches the preview.
                // Locked for this session — markThumbReady will not touch index 0.
                const randomDisplay = randomPick && randomPick.hasDisplay ? randomPick.display : "";
                items.append({
                    path: randomPick ? randomPick.path : "",
                    thumb: randomPick ? (randomPick.thumb || "") : "",
                    thumbUrl: randomDisplay ? ("file://" + randomDisplay) : "",
                    name: "~ Random ~",
                    isRandom: true,
                    hasThumb: !!(randomPick && randomPick.hasThumb)
                });
                for (let i = 0; i < parsed.length; i++) {
                    const p = parsed[i];
                    const url = p.hasDisplay ? ("file://" + p.display) : "";
                    if (url)
                        map[p.path] = url;
                    items.append({
                        path: p.path,
                        thumb: p.thumb,
                        thumbUrl: url,
                        name: p.name,
                        isRandom: false,
                        // hasThumb means the 2560 cache file exists (skip regen).
                        hasThumb: !!p.hasThumb
                    });
                }
                root.thumbMap = map;
                root.thumbsGen++;
                root.selectedIndex = 0;
                root.modelReady = true;
                root.open = true;
                root.enqueueMissingThumbs();
            }
        }
    }

}
