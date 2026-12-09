pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.settings.data

// The Music panel's backend (scripts/lis-music.py): mpv behind MPRIS, the library and the downloads
// It outlives hot reloads, as the panel's window goes away when the shell reloads
Singleton {
    id: root

    readonly property string script: Quickshell.shellPath("scripts/lis-music.py")
    // Version the endpoint so a daemon left running by an earlier shell reload
    // cannot keep handling downloads with old proxy or success-reporting logic.
    readonly property string socketPath: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/lis-music-v12.sock"
    readonly property string libraryPath: Quickshell.env("HOME") + "/.config/lis/music-library.json"

    // The queue as given to the backend: { path, title, artist, album, duration, art }
    property var queue: []
    property int index: -1
    property bool playing: false
    // "Stopped", "Paused" or "Playing"
    property string status: "Stopped"
    property real position: 0
    property real duration: 0
    property int volume: 70
    property bool shuffle: false
    // "off", "all" or "one"
    property string repeat: "off"
    readonly property var track: root.index >= 0 && root.index < root.queue.length ? root.queue[root.index] : null
    readonly property bool canNext: root.queue.length > 0 && (root.index < root.queue.length - 1 || root.repeat === "all")
    readonly property bool canPrevious: root.queue.length > 0 && (root.index > 0 || root.repeat === "all")

    // Saved library: { roots: [], tracks: [], favourites: [], playlists: [{ id, name, paths }], lastDir }
    property var library: ({ roots: [], tracks: [], trackOrder: [], favourites: [], playlists: [] })
    property var scanning: ({ running: false, done: 0, total: 0 })
    property var jobs: ({})
    property var _downloadedTracks: []
    property bool _rescanAfterDownload: false
    property real _lastDownloadId: 0
    property var _stateTrack: null

    // Where a download goes: the setting, then the last one used, then the default
    readonly property string downloadDir: {
        const chosen = SettingsData.s.music?.downloadDir ?? "";
        if (chosen !== "")
            return chosen;
        const last = root.library.lastDir ?? "";
        return last !== "" ? last : Quickshell.env("HOME") + "/Music/Downloads";
    }
    readonly property string downloadFormat: SettingsData.s.music?.downloadFormat ?? "best"

    readonly property bool ready: socket.connected
    readonly property var tracks: root.library.tracks ?? []
    readonly property var roots: root.library.roots ?? []
    readonly property var favourites: root.library.favourites ?? []
    readonly property var playlists: root.library.playlists ?? []

    // Path -> track, for the queue's and the favourites' lookups
    readonly property var byPath: {
        const map = {};
        const list = root.library.tracks ?? [];
        for (let i = 0; i < list.length; ++i)
            map[list[i].path] = list[i];
        return map;
    }

    function trackByPath(path: string): var {
        return root.byPath[path] ?? null;
    }

    onLibraryChanged: root.scheduleSave()

    // Nothing to save until the file is read, and the timer doesn't exist during construction
    function scheduleSave(): void {
        if (!root._loaded)
            return;
        _saveTimer.restart();
    }

    function play(paths: var, start: int): void {
        const items = [];
        for (let i = 0; i < paths.length; ++i) {
            const path = paths[i];
            const known = root.trackByPath(path);
            items.push(known ? Object.assign({}, known) : { path: path, title: path.split("/").pop() });
        }
        if (items.length === 0)
            return;
        root._send({ cmd: "play", items: items, index: Math.max(0, Math.min(start, items.length - 1)) });
    }

    // The queue the panel already sees, starting at its index
    function playCurrent(paths: var, start: int): void {
        root.play(paths, start);
    }

    // Puts the tracks after the queue's, playing on; nothing restarts
    function enqueue(tracks: var): void {
        const items = [];
        for (let i = 0; i < tracks.length; ++i) {
            const known = root.trackByPath(tracks[i].path);
            items.push(known ? Object.assign({}, known) : { path: tracks[i].path, title: tracks[i].title ?? "" });
        }
        if (items.length > 0)
            root._send({ cmd: "enqueue", items: items });
    }

    function toggle(): void {
        root._send({ cmd: "toggle" });
    }

    function next(): void {
        root._send({ cmd: "next" });
    }

    function previous(): void {
        root._send({ cmd: "previous" });
    }

    function seek(position: real): void {
        root._send({ cmd: "seek", position: position });
    }

    function setVolume(value: int): void {
        root._send({ cmd: "volume", value: value });
    }

    function setShuffle(on: bool): void {
        root._send({ cmd: "shuffle", on: on });
    }

    function setRepeat(mode: string): void {
        root._send({ cmd: "repeat", mode: mode });
    }

    function scan(): void {
        if (root.scanning.running)
            return;
        root.scanning = { running: true, done: 0, total: 0 };
        root._scanned = [];
        const scanRoots = Array.from(new Set(root.roots.concat([root.downloadDir]).filter(path => path !== "")));
        root._send({ cmd: "scan", roots: scanRoots });
    }

    function addRoot(folder: string): void {
        folder = folder.trim();
        if (folder === "" || root.roots.includes(folder))
            return;
        root.library = Object.assign({}, root.library, { roots: root.roots.concat([folder]) });
        root.scan();
    }

    function removeRoot(folder: string): void {
        root.library = Object.assign({}, root.library, {
            roots: root.roots.filter(r => r !== folder),
            tracks: root.tracks.filter(t => !t.path.startsWith(folder + "/")),
            trackOrder: (root.library.trackOrder ?? []).filter(path => !path.startsWith(folder + "/"))
        });
    }

    function isFavourite(path: string): bool {
        return root.favourites.includes(path);
    }

    function toggleFavourite(path: string): void {
        const next = root.isFavourite(path)
            ? root.favourites.filter(p => p !== path)
            : root.favourites.concat([path]);
        root.library = Object.assign({}, root.library, { favourites: next });
    }

    function addPlaylist(name: string): real {
        const id = Date.now();
        root.library = Object.assign({}, root.library, {
            playlists: root.playlists.concat([{ id: id, name: name.trim() || "New playlist", paths: [] }])
        });
        return id;
    }

    function removePlaylist(id: real): void {
        root.library = Object.assign({}, root.library, {
            playlists: root.playlists.filter(p => p.id !== id)
        });
    }

    function renamePlaylist(id: real, name: string): void {
        root.library = Object.assign({}, root.library, {
            playlists: root.playlists.map(p => p.id === id ? Object.assign({}, p, { name: name }) : p)
        });
    }

    function addToPlaylist(id: real, path: string): void {
        root.library = Object.assign({}, root.library, {
            playlists: root.playlists.map(p => p.id === id && !p.paths.includes(path)
                ? Object.assign({}, p, { paths: p.paths.concat([path]) }) : p)
        });
    }

    function removeFromPlaylist(id: real, path: string): void {
        root.library = Object.assign({}, root.library, {
            playlists: root.playlists.map(p => p.id === id
                ? Object.assign({}, p, { paths: p.paths.filter(e => e !== path) }) : p)
        });
    }

    // Moves a track's file to the trash and forgets it everywhere in the panel
    function deleteTrack(path: string): void {
        root.library = Object.assign({}, root.library, {
            tracks: root.tracks.filter(track => track.path !== path),
            trackOrder: (root.library.trackOrder ?? []).filter(e => e !== path),
            favourites: root.favourites.filter(e => e !== path),
            playlists: root.playlists.map(p => p.paths.includes(path)
                ? Object.assign({}, p, { paths: p.paths.filter(e => e !== path) }) : p)
        });
        root._downloadedTracks = root._downloadedTracks.filter(track => track.path !== path);
        root._send({ cmd: "remove", path: path });
    }

    function applyTrackOrder(paths: var): void {
        const byPath = new Map(root.tracks.map(track => [track.path, track]));
        const ordered = paths.map(path => byPath.get(path)).filter(track => track !== undefined);
        const included = new Set(ordered.map(track => track.path));
        root.library = Object.assign({}, root.library, {
            tracks: ordered.concat(root.tracks.filter(track => !included.has(track.path))),
            trackOrder: ordered.map(track => track.path)
        });
    }

    function download(url: string, format: string): real {
        const id = Math.max(Date.now(), root._lastDownloadId + 1);
        root._lastDownloadId = id;
        const request = {
            id: id,
            name: url,
            url: url,
            dir: root.downloadDir,
            format: format || root.downloadFormat,
            state: "queued",
            progress: 0,
            message: "Waiting for a download slot",
            done: 0,
            total: 1,
            files: [],
            tracks: []
        };
        root.jobs = Object.assign({}, root.jobs, { [id]: request });
        root._send({ cmd: "download", url: url, format: format || root.downloadFormat,
            dir: root.downloadDir, proxy: SettingsData.s.music?.proxyUrl ?? "",
            youtubeLogin: SettingsData.s.music?.youtubeLoginEnabled ?? false,
            spotifyLogin: SettingsData.s.music?.spotifyLoginEnabled ?? false,
            libraryTracks: root.tracks.map(track => ({ path: track.path, title: track.title, artist: track.artist })),
            id: id });
        return id;
    }

    function cancelDownload(id: real): void {
        const job = root.jobs[id];
        if (job && ["queued", "resolving", "downloading", "tagging"].includes(job.state)) {
            root.jobs = Object.assign({}, root.jobs, {
                [id]: Object.assign({}, job, { state: "cancelled", message: "Cancelled" })
            });
        }
        root._send({ cmd: "cancel-download", id: id });
    }

    function clearDownloads(): void {
        root._send({ cmd: "clear-downloads" });
    }

    function formatTime(seconds: real): string {
        if (!(seconds >= 0) || isNaN(seconds))
            return "0:00";
        const total = Math.floor(seconds);
        const hours = Math.floor(total / 3600);
        const minutes = Math.floor((total % 3600) / 60);
        const rest = total % 60;
        if (hours > 0)
            return hours + ":" + (minutes < 10 ? "0" : "") + minutes + ":" + (rest < 10 ? "0" : "") + rest;
        return minutes + ":" + (rest < 10 ? "0" : "") + rest;
    }

    // --- socket

    property string _carry: ""
    property var _scanned: []
    property bool _loaded: false

    // Held until the backend is up, so the panel's first click isn't lost
    property var _pending: []

    function _send(message: var): void {
        if (!socket.connected) {
            root._pending.push(message);
            return;
        }
        socket.write(JSON.stringify(message) + "\n");
    }

    function _flush(): void {
        const pending = root._pending;
        root._pending = [];
        for (const message of pending)
            socket.write(JSON.stringify(message) + "\n");
    }

    function _onLine(line: string): void {
        let message = null;
        try {
            message = JSON.parse(line);
        } catch (e) {
            return;
        }
        switch (message.event) {
        case "state":
            root.playing = message.playing;
            root.status = message.status;
            root.position = message.position;
            root.duration = message.duration;
            root.volume = Math.round(message.volume);
            root.shuffle = message.shuffle;
            root.repeat = message.repeat;
            root.index = message.index;
            root._stateTrack = message.track ?? null;
            if (message.track && root.index >= 0 && root.index < root.queue.length)
                root.queue = root.queue.map((item, i) => i === root.index ? Object.assign({}, item, message.track) : item);
            break;
        case "queue":
            {
                const items = (message.items ?? []).slice();
                const index = message.index ?? -1;
                if (root._stateTrack && index >= 0 && index < items.length
                    && items[index].path === root._stateTrack.path)
                    items[index] = Object.assign({}, items[index], root._stateTrack);
                root.queue = items;
                root.index = index;
            }
            break;
        case "scan":
            root._scanned = root._scanned.concat(message.tracks ?? []);
            root.scanning = { running: !message.done, done: root._scanned.length, total: message.total || root._scanned.length };
            if (message.done)
                root._finishScan();
            break;
        case "art":
            root._art(message.art ?? {});
            break;
        case "download":
            root.jobs = Object.assign({}, root.jobs, { [message.job.id]: message.job });
            if (message.job.state === "done") {
                for (const track of message.job.tracks ?? [])
                    root._addTrack(track);
                const folder = (message.job.dir || "");
                if (folder !== "" && root.library.lastDir !== folder)
                    root.library = Object.assign({}, root.library, { lastDir: folder });
                if (root.scanning.running)
                    root._rescanAfterDownload = true;
                else
                    root.scan();
            }
            break;
        case "downloads":
            { const jobs = {}; for (const job of message.jobs ?? []) jobs[job.id] = job; root.jobs = jobs; }
            break;
        case "downloaded":
            root._addTrack(message.track);
            break;
        case "removed":
            // The file stayed where it was: whatever the reason, a scan puts
            // the library back the way the disk has it.
            if (!message.ok) {
                console.warn("[music] could not delete", message.path, message.error ?? "");
                root.scan();
            }
            break;
        }
    }

    function _finishScan(): void {
        // Keep downloaded tracks that live outside the scanned library roots.
        // Keep recent downloads too: a scan can start before a download finishes
        // and its result would otherwise replace that newly added track.
        const scannedPaths = new Set(root._scanned.map(track => track.path));
        const externalTracks = root.tracks.filter(track =>
            !root.roots.some(folder => track.path === folder || track.path.startsWith(folder.replace(/\/$/, "") + "/"))
            && !scannedPaths.has(track.path));
        const downloadedTracks = root._downloadedTracks.filter(track => !scannedPaths.has(track.path));
        const merged = new Map();
        for (const track of root._scanned.concat(externalTracks, downloadedTracks))
            merged.set(track.path, track);
        const canonical = root._canonicalizeTracks(Array.from(merged.values()));
        const oldOrder = new Map();
        root.tracks.forEach((track, index) => {
            const identity = root._trackIdentity(track);
            if (!oldOrder.has(identity))
                oldOrder.set(identity, index);
        });
        canonical.tracks.sort((a, b) => {
            const aIndex = oldOrder.get(root._trackIdentity(a)) ?? Number.MAX_VALUE;
            const bIndex = oldOrder.get(root._trackIdentity(b)) ?? Number.MAX_VALUE;
            return aIndex - bIndex;
        });
        root.library = Object.assign({}, root.library, { tracks: canonical.tracks });
        root._applyTrackAliases(canonical.aliases);
        root.scanning = { running: false, done: root._scanned.length, total: root._scanned.length };
        root._scanned = [];
        if (root._rescanAfterDownload) {
            root._rescanAfterDownload = false;
            Qt.callLater(() => root.scan());
        }
    }

    // The backend read a cover a track was missing
    function _art(art: var): void {
        const paths = Object.keys(art);
        if (paths.length === 0)
            return;
        const sets = t => art[t.path] !== undefined ? Object.assign({}, t, { art: art[t.path] }) : t;
        root.library = Object.assign({}, root.library, { tracks: root.tracks.map(sets) });
        root.queue = root.queue.map(sets);
    }

    function _addTrack(track: var): void {
        if (!track || !track.path)
            return;
        const downloaded = root._canonicalizeTracks(root._downloadedTracks.filter(existing => existing.path !== track.path).concat([track]));
        root._downloadedTracks = downloaded.tracks;
        const library = root._canonicalizeTracks(root.tracks.filter(existing => existing.path !== track.path).concat([track]));
        root.library = Object.assign({}, root.library, { tracks: library.tracks });
        root._applyTrackAliases(library.aliases);
    }

    function _normalizedTrackName(value: string): string {
        return String(value ?? "").trim().toLowerCase()
            .replace(/\s*\(\d+\)\s*$/, "").replace(/[^a-z0-9\u0080-\uFFFF]+/g, "");
    }

    function _trackIdentity(track: var): string {
        const clean = value => root._normalizedTrackName(value);
        const artist = clean(track.artist);
        let title = clean(track.title);
        if (title === "") {
            const base = String(track.path ?? "").split("/").pop() ?? "";
            title = clean(base.replace(/\.[^.]+$/, ""));
        }
        return artist !== "" || title !== "" ? artist + "|" + title : "path|" + String(track.path ?? "");
    }

    function _canonicalizeTracks(tracks: var): var {
        const identities = new Map();
        const aliases = {};
        const result = [];
        for (const track of tracks) {
            if (!track || !track.path)
                continue;
            const key = root._trackIdentity(track);
            const canonical = identities.get(key);
            if (canonical) {
                aliases[track.path] = canonical.path;
                continue;
            }
            identities.set(key, track);
            result.push(track);
        }
        return { tracks: result, aliases: aliases };
    }

    function _applyTrackAliases(aliases: var): void {
        const pathsByName = new Map();
        for (const track of root.tracks) {
            const base = String(track.path ?? "").split("/").pop() ?? "";
            const fileName = root._normalizedTrackName(base.replace(/\.[^.]+$/, ""));
            const metadataName = root._normalizedTrackName((track.artist ?? "") + " " + (track.title ?? ""));
            if (fileName !== "" && !pathsByName.has(fileName))
                pathsByName.set(fileName, track.path);
            if (metadataName !== "" && !pathsByName.has(metadataName))
                pathsByName.set(metadataName, track.path);
        }
        const remap = path => {
            if (aliases[path])
                return aliases[path];
            const base = String(path ?? "").split("/").pop() ?? "";
            const name = root._normalizedTrackName(base.replace(/\.[^.]+$/, ""));
            return pathsByName.get(name) ?? path;
        };
        const favourites = Array.from(new Set(root.favourites.map(remap)));
        const playlists = root.playlists.map(list => Object.assign({}, list, {
            paths: Array.from(new Set((list.paths ?? []).map(remap)))
        }));
        const trackOrder = Array.from(new Set((root.library.trackOrder ?? []).map(remap)));
        root.library = Object.assign({}, root.library, {
            favourites: favourites, playlists: playlists, trackOrder: trackOrder
        });
    }

    Socket {
        id: socket

        path: root.socketPath

        parser: SplitParser {
            onRead: line => root._onLine(line)
        }

        onConnectedChanged: {
            console.log("[music-debug] connected", socket.connected, root.socketPath);
            if (socket.connected) {
                root._attempts = 0;
                root._flush();
                root._send({ cmd: "downloads" });
                // The library may still be loading, and an empty scan would drop what it holds
                if (root._loaded && root.roots.length > 0 && !root.scanning.running)
                    root.scan();
            }
        }
    }

    property int _attempts: 0

    // Starts it when the panel first needs it, and after a crash
    Timer {
        interval: 1000
        repeat: true
        running: root._wanted && !socket.connected
        triggeredOnStart: true
        onTriggered: {
            console.log("[music-debug] retry", root.socketPath);
            socket.connected = true;
            if (root._attempts % 3 === 0)
                Quickshell.execDetached(["python3", root.script]);
            root._attempts++;
        }
    }

    // Built on the first open, so the shell's startup is untouched
    property bool _wanted: false

    function start(): void {
        if (root._wanted)
            return;
        root._wanted = true;
        socket.connected = true;
    }

    FileView {
        id: store

        path: root.libraryPath
        blockWrites: true
        printErrors: false
        watchChanges: true

        onFileChanged: reload()
        onLoaded: root._load(text())
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound)
                root._load("");
        }
    }

    function _load(text: string): void {
        if (root._loaded)
            return;
        let parsed = null;
        try {
            parsed = text === "" ? {} : JSON.parse(text);
        } catch (e) {
            parsed = {};
        }
        const canonical = root._canonicalizeTracks(Array.isArray(parsed.tracks) ? parsed.tracks : []);
        root.library = {
            roots: Array.isArray(parsed.roots) ? parsed.roots : (parsed.roots === undefined ? [Quickshell.env("HOME") + "/Music"] : []),
            tracks: canonical.tracks,
            trackOrder: Array.isArray(parsed.trackOrder) ? parsed.trackOrder : [],
            favourites: Array.isArray(parsed.favourites) ? parsed.favourites : [],
            playlists: Array.isArray(parsed.playlists) ? parsed.playlists : [],
            lastDir: typeof parsed.lastDir === "string" ? parsed.lastDir : ""
        };
        root._applyTrackAliases(canonical.aliases);
        root._loaded = true;
        if (root.ready && root.roots.length > 0)
            root.scan();
    }

    Timer {
        id: _saveTimer

        interval: 400
        onTriggered: {
            if (!root._loaded)
                return;
            const data = {
                roots: root.roots,
                tracks: root.tracks,
                trackOrder: root.library.trackOrder ?? [],
                favourites: root.favourites,
                playlists: root.playlists,
                lastDir: root.library.lastDir ?? ""
            };
            store.setText(JSON.stringify(data));
        }
    }
}
