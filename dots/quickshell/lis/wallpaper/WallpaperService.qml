pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.tools

// Wallpaper library, presets and the active wallpaper for each screen
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string libraryDir: root.home + "/.config/lis/wallpapers"
    readonly property string statePath: root.home + "/.config/lis/wallpaper-state.json"
    readonly property string scriptPath: Quickshell.shellPath("scripts/wallpaper-library.py")

    // [{ path, name, title, preset, wallpapers, missing, width, height, size, mtime }]
    property var library: []
    // Only the JSON presets are shown in the selector
    readonly property var presets: root.library.filter(e => e.preset)
    readonly property var enabledPresets: root.presets.filter(e => e.enabled !== false)
    // Enabled presets by group, in preset order
    readonly property var presetGroups: {
        const groups = [];
        for (const entry of root.enabledPresets) {
            const name = (entry.group ?? "").trim();
            let group = groups.find(g => g.name === name);
            if (!group) {
                group = { name: name, presets: [] };
                groups.push(group);
            }
            group.presets.push(entry);
        }
        return groups;
    }
    readonly property var media: root.library.filter(e => !e.preset)
    property bool scanning: false
    property bool _scanQueued: false
    property var _pendingOrder: null

    // monitor key -> active wallpaper
    property var wallpapers: ({})
    // source path -> { path, stamp, width, height }
    property var previews: ({})
    // paths referenced by presets that aren't on disk
    property var missingPaths: ({})
    property string error: ""
    // True while the selector is open, so the lock blur waits for the final wallpaper
    property bool browsing: false

    property var _saveQueue: []
    property bool _saving: false
    property var _activeSave: null

    property var _previewTried: ({})
    property var _previewPending: []
    property bool _previewRunning: false

    signal presetSaved(string oldPath, string newPath, string name)
    signal presetSaveFailed(string name, int code, string message)
    signal mediaAdded(var paths)

    function expandPath(path: string): string {
        if (typeof path !== "string" || path === "")
            return "";
        return path.replace(/^~(?=\/|$)/, root.home);
    }

    function fileUrl(path: string): string {
        const clean = root.expandPath(path);
        return clean === "" ? "" : "file://" + clean.split("/").map(encodeURIComponent).join("/");
    }

    function previewInfo(path: string): var {
        if (path === "")
            return null;
        const clean = root.expandPath(path);
        return root.previews[clean] ?? root.previews[path] ?? null;
    }

    function previewUrl(path: string): string {
        const info = root.previewInfo(path);
        if (info) {
            const url = root.fileUrl(info.path);
            return info.stamp ? url + "?v=" + info.stamp : url;
        }
        return root.fileUrl(path);
    }

    function orientationOf(path: string): string {
        const info = root.previewInfo(path);
        if (info && info.width > 0 && info.height > 0)
            return info.width >= info.height ? "landscape" : "portrait";
        const clean = root.expandPath(path);
        const entry = root.media.find(e => e.path === clean);
        if (entry && entry.width > 0 && entry.height > 0)
            return entry.width >= entry.height ? "landscape" : "portrait";
        return "";
    }

    function isMissing(path: string): bool {
        if (path === "")
            return false;
        return root.missingPaths[root.expandPath(path)] === true;
    }

    function screenByName(name: string): var {
        return Quickshell.screens.find(s => s.name === name) ?? null;
    }

    function hyprMonitorFor(name: string): var {
        return (HyprlandData.monitors ?? []).find(m => m.name === name) ?? null;
    }

    // Accepts a ShellScreen, a screen info object or a monitor name
    function monitorInfo(screen: var): var {
        const name = typeof screen === "string" ? screen : (screen?.name ?? "");
        const q = (typeof screen === "object" && screen && screen.width !== undefined)
            ? screen
            : (Quickshell.screens.find(s => s.name === name) ?? null);
        const hm = root.hyprMonitorFor(name);
        let desc = (hm?.description ?? "").trim();
        if (desc === "" && q) {
            const parts = [];
            if (q.model)
                parts.push(q.model);
            if (q.serialNumber)
                parts.push(q.serialNumber);
            desc = parts.join(" ").trim();
        }
        let w = q?.width ?? 0;
        let h = q?.height ?? 0;
        if ((w <= 0 || h <= 0) && hm) {
            w = hm.width ?? 0;
            h = hm.height ?? 0;
            if (((hm.transform ?? 0) % 2) === 1) {
                const t = w;
                w = h;
                h = t;
            }
        }
        const portrait = (w > 0 && h > 0) ? h > w : (((hm?.transform ?? 0) % 2) === 1);
        return {
            name: name,
            description: desc,
            orientation: portrait ? "portrait" : "landscape",
            width: w,
            height: h
        };
    }

    function monitorId(screen: var): string {
        const info = root.monitorInfo(screen);
        if (info.description !== "")
            return "desc:" + info.description;
        if (info.name !== "")
            return "conn:" + info.name;
        return "orient:" + info.orientation;
    }

    function screenList(): var {
        const list = [];
        for (let i = 0; i < Quickshell.screens.length; i++) {
            const s = Quickshell.screens[i];
            const info = root.monitorInfo(s);
            list.push({
                name: s.name,
                id: root.monitorId(s),
                description: info.description,
                orientation: info.orientation,
                width: s.width,
                height: s.height,
                x: s.x,
                y: s.y
            });
        }
        list.sort((a, b) => (a.x - b.x) || (a.y - b.y) || a.name.localeCompare(b.name));
        return list;
    }

    function _mapMatchesMachine(map: var): bool {
        if (!map || typeof map !== "object")
            return false;
        const keys = Object.keys(map);
        for (let i = 0; i < Quickshell.screens.length; i++) {
            const screen = Quickshell.screens[i];
            const info = root.monitorInfo(screen);
            const id = root.monitorId(screen);
            for (const key of keys) {
                if (key === id || key === "conn:" + info.name || key === info.name)
                    return true;
            }
        }
        return false;
    }

    // Description, then connector name, then orientation
    function resolveWallpaper(map: var, screen: var): string {
        if (!map || typeof map !== "object")
            return "";
        const info = root.monitorInfo(screen);
        if (info.description !== "") {
            const value = map["desc:" + info.description];
            if (typeof value === "string" && value !== "")
                return root.expandPath(value);
        }
        const connectorKeys = ["conn:" + info.name, info.name];
        for (const key of connectorKeys) {
            const value = map[key];
            if (typeof value === "string" && value !== "")
                return root.expandPath(value);
        }
        const oriented = map["orient:" + info.orientation];
        if (typeof oriented === "string" && oriented !== "")
            return root.expandPath(oriented);
        // A preset from another machine: match by the image's orientation
        if (!root._mapMatchesMachine(map)) {
            for (const key of Object.keys(map)) {
                const value = map[key];
                if (typeof value !== "string" || value === "")
                    continue;
                if (root.orientationOf(value) === info.orientation)
                    return root.expandPath(value);
            }
        }
        return "";
    }

    function wallpaperFor(monitorName: string): string {
        const screen = root.screenByName(monitorName) ?? { name: monitorName, width: 0, height: 0 };
        return root.resolveWallpaper(root.wallpapers, screen);
    }

    function _normalizeKey(key: string): string {
        const screen = root.screenByName(key);
        if (screen)
            return root.monitorId(screen);
        if (typeof key === "string" && key.startsWith("conn:")) {
            const s = root.screenByName(key.slice(5));
            if (s)
                return root.monitorId(s);
        }
        return key;
    }

    function _saveState(): void {
        stateFile.setText(JSON.stringify(root.wallpapers, null, 2) + "\n");
    }

    // A map of monitor -> path; only what changed is applied
    function applyMap(map: var): void {
        root.error = "";
        const next = Object.assign({}, root.wallpapers);
        let changed = false;
        for (const rawKey of Object.keys(map)) {
            const path = map[rawKey];
            if (typeof path !== "string" || path === "")
                continue;
            const key = root._normalizeKey(rawKey);
            const value = root.expandPath(path);
            if (next[key] === value)
                continue;
            next[key] = value;
            changed = true;
        }
        if (!changed)
            return;
        root.wallpapers = next;
        root._saveState();
    }

    function applyToAll(path: string): void {
        const clean = root.expandPath(path);
        if (clean === "")
            return;
        const map = {};
        for (const screen of Quickshell.screens)
            map[root.monitorId(screen)] = clean;
        root.applyMap(map);
    }

    function applyToMonitor(path: string, monitorName: string): void {
        const clean = root.expandPath(path);
        const screen = root.screenByName(monitorName);
        if (clean === "" || !screen)
            return;
        root.applyMap({ [root.monitorId(screen)]: clean });
    }

    function _snapshotMap(snapshot: var): var {
        const next = {};
        if (snapshot && typeof snapshot === "object") {
            for (const key of Object.keys(snapshot)) {
                const value = snapshot[key];
                if (typeof value === "string" && value !== "")
                    next[root._normalizeKey(key)] = root.expandPath(value);
            }
        }
        return next;
    }

    function restoreWallpapers(snapshot: var): void {
        root.wallpapers = root._snapshotMap(snapshot);
        root._saveState();
    }

    function commitImageSelection(path: string, monitorName: string, allMonitors: bool, snapshot: var): void {
        const clean = root.expandPath(path);
        if (clean === "")
            return;
        if (allMonitors) {
            root.applyToAll(clean);
            return;
        }
        const next = root._snapshotMap(snapshot);
        const screen = root.screenByName(monitorName);
        if (screen)
            next[root.monitorId(screen)] = clean;
        root.error = "";
        root.wallpapers = next;
        root._saveState();
    }

    function applyEntry(entry: var): void {
        if (!entry)
            return;
        if (entry.preset) {
            const map = {};
            for (const screen of Quickshell.screens) {
                const path = root.resolveWallpaper(entry.wallpapers ?? {}, screen);
                if (path !== "" && !root.isMissing(path))
                    map[root.monitorId(screen)] = path;
            }
            root.applyMap(map);
        } else {
            root.applyToAll(entry.path);
        }
    }

    function matchingPresetEntry(): var {
        const screens = Quickshell.screens;
        if (screens.length === 0)
            return null;
        for (const entry of root.presets) {
            let match = true;
            let assigned = false;
            for (const screen of screens) {
                const expected = root.resolveWallpaper(entry.wallpapers ?? {}, screen);
                if (expected === "")
                    continue;
                assigned = true;
                if (expected !== root.wallpaperFor(screen.name)) {
                    match = false;
                    break;
                }
            }
            if (match && assigned)
                return entry;
        }
        return null;
    }

    function presetsInGroup(group: string): var {
        const name = (group ?? "").trim();
        return root.enabledPresets.filter(e => (e.group ?? "").trim() === name);
    }

    function _enqueueSave(name: string, wallpapers: var, oldPath: string, enabled: bool, group: string): void {
        const clean = (name ?? "").trim();
        if (clean === "") {
            root.presetSaveFailed(clean, 2, "Name it to save");
            return;
        }
        root._saveQueue = root._saveQueue.concat([{
            name: clean,
            wallpapers: wallpapers ?? ({}),
            oldPath: oldPath ?? "",
            enabled: enabled !== false,
            group: (group ?? "").trim()
        }]);
        root._nextSave();
    }

    function savePresetSilent(name: string, wallpapers: var, oldPath: string, enabled: bool, group: string): void {
        root._enqueueSave(name, wallpapers, oldPath, enabled, group);
    }

    function _nextSave(): void {
        if (root._saving || root._saveQueue.length === 0)
            return;
        const req = root._saveQueue[0];
        root._saveQueue = root._saveQueue.slice(1);
        const args = ["python3", root.scriptPath, "save-preset"];
        if (req.oldPath !== "")
            args.push("--old", req.oldPath);
        args.push(req.enabled === false ? "--disabled" : "--enabled");
        args.push("--group", req.group ?? "");
        args.push(req.name);
        const map = req.wallpapers ?? {};
        for (const key of Object.keys(map)) {
            const path = map[key];
            if (typeof path === "string" && path !== "")
                args.push(key, root.expandPath(path));
        }
        root._activeSave = req;
        root._saving = true;
        root.error = "";
        presetSaver.command = args;
        presetSaver.running = true;
    }

    function deletePreset(path: string): void {
        if (path === "")
            return;
        root.error = "";
        presetDeleter.command = ["python3", root.scriptPath, "delete-preset", path];
        presetDeleter.running = true;
    }

    function addMedia(paths: var): void {
        if (!paths || paths.length === 0)
            return;
        root.error = "";
        mediaAdder.command = ["python3", root.scriptPath, "add"].concat(paths.map(p => root.expandPath(p)));
        mediaAdder.running = true;
    }

    function removeMedia(paths: var): void {
        if (!paths || paths.length === 0)
            return;
        root.error = "";
        mediaRemover.command = ["python3", root.scriptPath, "remove-media"].concat(paths.map(p => root.expandPath(p)));
        mediaRemover.running = true;
    }

    function reorderPresets(paths: var): void {
        if (paths.length === 0)
            return;
        root.error = "";
        const rank = {};
        for (let i = 0; i < paths.length; i++)
            rank[paths[i]] = i;
        const presets = root.library.filter(e => e.preset);
        presets.sort((a, b) => (rank[a.path] ?? 1e9) - (rank[b.path] ?? 1e9));
        root.library = presets.concat(root.library.filter(e => !e.preset));
        if (orderSaver.running) {
            root._pendingOrder = paths;
            return;
        }
        root._startOrderSave(paths);
    }

    function _startOrderSave(paths: var): void {
        orderSaver.command = ["python3", root.scriptPath, "save-order"].concat(paths);
        orderSaver.running = true;
    }

    function _defaultFor(screenName: string): string {
        const screen = root.screenByName(screenName) ?? { name: screenName };
        for (const entry of root.enabledPresets) {
            const path = root.resolveWallpaper(entry.wallpapers ?? {}, screen);
            if (path !== "" && !root.isMissing(path))
                return path;
        }
        for (const entry of root.enabledPresets) {
            const paths = Object.values(entry.wallpapers ?? {});
            for (const path of paths) {
                if (path && !root.isMissing(path))
                    return root.expandPath(path);
            }
        }
        for (const entry of root.media) {
            if (entry.path)
                return entry.path;
        }
        return "";
    }

    // Picks something sensible for screens that have no wallpaper yet
    function _ensureDefaults(): void {
        if (root.library.length === 0)
            return;
        if (Quickshell.screens.length > 0 && (HyprlandData.monitors?.length ?? 0) < Quickshell.screens.length)
            return;
        const next = Object.assign({}, root.wallpapers);
        let changed = false;
        for (const screen of Quickshell.screens) {
            if (root.resolveWallpaper(root.wallpapers, screen) !== "")
                continue;
            const path = root._defaultFor(screen.name);
            if (path !== "") {
                next[root.monitorId(screen)] = path;
                changed = true;
            }
        }
        if (changed) {
            root.wallpapers = next;
            root._saveState();
        }
    }

    function scanLibrary(): void {
        if (scanner.running) {
            root._scanQueued = true;
            return;
        }
        root.scanning = true;
        scanner.running = true;
    }

    function _startPreviewsFor(paths: var): void {
        if (!paths || paths.length === 0)
            return;
        if (root._previewRunning) {
            root._previewPending = root._previewPending.concat(paths);
            return;
        }
        root._previewRunning = true;
        previewer.command = ["python3", root.scriptPath, "previews"].concat(paths);
        previewer.running = true;
    }

    function nextPreset(delta: int): string {
        const list = root.enabledPresets;
        if (list.length === 0)
            return "";
        const current = root.matchingPresetEntry();
        let index = current ? list.findIndex(e => e.path === current.path) : -1;
        if (index < 0)
            index = delta > 0 ? 0 : list.length - 1;
        else
            index = ((index + delta) % list.length + list.length) % list.length;
        const entry = list[index];
        root.applyEntry(entry);
        return entry.title;
    }

    function applyPresetList(titles: var, excludeCurrent: bool): string {
        let pool = root.enabledPresets;
        if (titles && titles.length > 0)
            pool = pool.filter(e => titles.includes(e.title));
        if (pool.length === 0)
            return "";
        const current = root.matchingPresetEntry();
        if (excludeCurrent && pool.length > 1)
            pool = pool.filter(e => e.path !== (current?.path ?? ""));
        const entry = pool[Math.floor(Math.random() * pool.length)];
        root.applyEntry(entry);
        return entry.title;
    }

    function randomPreset(excludeCurrent: bool): string {
        return root.applyPresetList([], excludeCurrent);
    }

    function applyByName(name: string): string {
        const query = (name ?? "").trim().toLowerCase();
        if (query === "")
            return "";
        const preset = root.presets.find(e =>
            e.title.toLowerCase() === query || e.name.toLowerCase() === query
            || e.title.toLowerCase() === query + ".json" || e.name.toLowerCase() === query + ".json");
        if (preset) {
            root.applyEntry(preset);
            return preset.title;
        }
        const image = root.media.find(e =>
            e.title.toLowerCase() === query || e.name.toLowerCase() === query
            || e.path.split("/").pop().toLowerCase() === query);
        if (image) {
            root.applyToAll(image.path);
            return image.title || image.name;
        }
        return "";
    }

    readonly property var unusedMedia: {
        const used = {};
        for (const entry of root.presets) {
            const map = entry.wallpapers ?? {};
            for (const key of Object.keys(map)) {
                if (typeof map[key] === "string" && map[key] !== "")
                    used[root.expandPath(map[key])] = true;
            }
        }
        for (const key of Object.keys(root.wallpapers)) {
            if (typeof root.wallpapers[key] === "string" && root.wallpapers[key] !== "")
                used[root.expandPath(root.wallpapers[key])] = true;
        }
        return root.media.filter(e => !used[root.expandPath(e.path)]);
    }

    Process {
        id: scanner

        command: ["python3", root.scriptPath, "scan"]

        stdout: StdioCollector {
            id: scannerOut
        }
        stderr: StdioCollector {
            id: scannerErr
        }

        onExited: code => {
            root.scanning = false;
            if (code !== 0) {
                console.warn("[wallpaper] library scan failed:", scannerErr.text.trim());
                root.error = "Couldn't read the wallpaper library";
            } else {
                try {
                    const data = JSON.parse(scannerOut.text);
                    root.library = Array.isArray(data.entries) ? data.entries : [];
                    root.previews = data.previews && typeof data.previews === "object" ? data.previews : ({});
                    const missing = {};
                    if (Array.isArray(data.missing)) {
                        for (const path of data.missing)
                            missing[root.expandPath(path)] = true;
                    }
                    root.missingPaths = missing;
                    root._ensureDefaults();
                    const needs = Array.isArray(data.needsPreviews) ? data.needsPreviews : [];
                    const fresh = needs.filter(p => !root._previewTried[p]);
                    if (fresh.length > 0) {
                        const tried = Object.assign({}, root._previewTried);
                        for (const p of fresh)
                            tried[p] = true;
                        root._previewTried = tried;
                        root._startPreviewsFor(fresh);
                    }
                } catch (e) {
                    console.warn("[wallpaper] bad library output:", e);
                    root.error = "Couldn't read the wallpaper library";
                }
            }
            if (root._scanQueued) {
                root._scanQueued = false;
                root.scanLibrary();
            }
        }
    }

    Process {
        id: previewer

        stdout: StdioCollector {
            id: previewerOut
        }
        stderr: StdioCollector {
            id: previewerErr
        }

        onExited: code => {
            root._previewRunning = false;
            if (code !== 0)
                console.warn("[wallpaper] making previews failed:", previewerErr.text.trim());
            const pending = root._previewPending;
            root._previewPending = [];
            if (pending.length > 0) {
                root._startPreviewsFor(pending);
            } else if (code === 0) {
                root.scanLibrary();
            }
        }
    }

    Process {
        id: presetSaver

        stdout: StdioCollector {
            id: presetSaverOut
        }
        stderr: StdioCollector {
            id: presetSaverErr
        }

        onExited: code => {
            const req = root._activeSave;
            root._activeSave = null;
            root._saving = false;
            if (code === 0) {
                let newPath = "";
                try {
                    const data = JSON.parse(presetSaverOut.text);
                    newPath = data.path ?? "";
                } catch (e) {
                    console.warn("[wallpaper] bad save-preset output:", e);
                }
                if (newPath !== "") {
                    root.presetSaved(req?.oldPath ?? "", newPath, req?.name ?? "");
                    root.scanLibrary();
                } else {
                    const message = "Couldn't save the preset";
                    root.error = message;
                    root.presetSaveFailed(req?.name ?? "", 1, message);
                }
            } else {
                let message = presetSaverErr.text.trim();
                if (message === "")
                    message = code === 3 ? "Another preset is called " + (req?.name ?? "") : "Couldn't save the preset";
                if (code !== 3)
                    console.warn("[wallpaper] saving preset failed:", message);
                root.error = message;
                root.presetSaveFailed(req?.name ?? "", code, message);
            }
            root._nextSave();
        }
    }

    Process {
        id: presetDeleter

        stdout: StdioCollector {
            id: presetDeleterOut
        }
        stderr: StdioCollector {
            id: presetDeleterErr
        }

        onExited: code => {
            if (code !== 0) {
                console.warn("[wallpaper] deleting preset failed:", presetDeleterErr.text.trim());
                root.error = "Couldn't delete the preset";
            }
            root.scanLibrary();
        }
    }

    Process {
        id: mediaAdder

        stdout: StdioCollector {
            id: mediaAdderOut
        }
        stderr: StdioCollector {
            id: mediaAdderErr
        }

        onExited: code => {
            if (code !== 0) {
                console.warn("[wallpaper] adding wallpaper failed:", mediaAdderErr.text.trim());
                root.error = "Couldn't add the wallpaper";
                root.mediaAdded([]);
                return;
            }
            let added = [];
            try {
                const data = JSON.parse(mediaAdderOut.text);
                if (Array.isArray(data))
                    added = data;
            } catch (e) {
                console.warn("[wallpaper] bad add output:", e);
                root.error = "Couldn't add the wallpaper";
            }
            root.mediaAdded(added);
            root.scanLibrary();
        }
    }

    Process {
        id: mediaRemover

        stdout: StdioCollector {
            id: mediaRemoverOut
        }
        stderr: StdioCollector {
            id: mediaRemoverErr
        }

        onExited: code => {
            if (code !== 0) {
                console.warn("[wallpaper] removing wallpaper failed:", mediaRemoverErr.text.trim());
                root.error = mediaRemoverErr.text.trim() || "Couldn't remove the image";
            }
            root.scanLibrary();
        }
    }

    Process {
        id: orderSaver

        stdout: StdioCollector {
            id: orderSaverOut
        }
        stderr: StdioCollector {
            id: orderSaverErr
        }

        onExited: code => {
            if (root._pendingOrder !== null) {
                const next = root._pendingOrder;
                root._pendingOrder = null;
                root._startOrderSave(next);
                return;
            }
            if (code !== 0) {
                console.warn("[wallpaper] saving preset order failed:", orderSaverErr.text.trim());
                root.error = "Couldn't save the preset order";
            }
        }
    }

    Process {
        id: watcher

        command: ["python3", root.scriptPath, "watch"]
        running: true

        stdout: SplitParser {
            onRead: data => {
                if (data.trim() === "changed")
                    watchDebounce.restart();
            }
        }

        onExited: watcherRestart.restart()
    }

    Timer {
        id: watcherRestart
        interval: 2000
        onTriggered: watcher.running = true
    }

    Timer {
        id: watchDebounce
        interval: 450
        onTriggered: root.scanLibrary()
    }

    FileView {
        id: stateFile

        path: root.statePath
        blockWrites: true
        printErrors: false
    }

    property Connections _screensWatcher: Connections {
        target: Quickshell

        function onScreensChanged() {
            root._ensureDefaults();
        }
    }

    property Connections _monitorWatcher: Connections {
        target: HyprlandData

        function onMonitorsChanged() {
            root._ensureDefaults();
        }
    }

    Component.onCompleted: {
        stateFile.waitForJob();
        try {
            const data = JSON.parse(stateFile.text() || "{}");
            const clean = {};
            if (data && typeof data === "object" && !Array.isArray(data)) {
                for (const monitor of Object.keys(data)) {
                    if (typeof data[monitor] === "string" && data[monitor] !== "")
                        clean[monitor] = data[monitor];
                }
            }
            root.wallpapers = clean;
        } catch (e) {
            root.wallpapers = {};
        }
        root.scanLibrary();
    }
}
