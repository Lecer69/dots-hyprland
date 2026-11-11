pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.settings.data

// cliphist history for the launcher, kept current so the clipboard view opens instantly
Singleton {
    id: root

    readonly property string _cacheHome: Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")
    // Only watched for changes, never read
    readonly property string dbPath: Quickshell.env("CLIPHIST_DB_PATH") || (root._cacheHome + "/cliphist/db")
    readonly property string thumbDir: root._cacheHome + "/lis/clipthumbs"

    // Newest first: `cliphist list` lines and their search text, in one object so they update together
    property var history: ({ lines: [], search: [] })

    // id -> thumbnail url, once on disk
    property var thumbs: ({})

    function idOf(line) {
        const tab = line.indexOf("\t")
        return tab < 0 ? line : line.slice(0, tab)
    }

    function textOf(line) {
        const tab = line.indexOf("\t")
        return tab < 0 ? "" : line.slice(tab + 1)
    }

    // "[[ binary data 101 KiB png 1160x477 ]]" -> { size, format, width, height }
    function imageInfo(line) {
        const m = root.textOf(line).match(/^\[\[ binary data (.+) (\w+) (\d+)x(\d+) \]\]$/)
        return m ? { size: m[1], format: m[2], width: Number(m[3]), height: Number(m[4]) } : null
    }

    function filter(query) {
        const h = root.history
        const q = query.toLowerCase()
        if (q.length === 0) return h.lines

        const out = []
        for (let i = 0; i < h.lines.length; i++) {
            if (h.search[i].includes(q)) out.push(h.lines[i])
        }
        return out
    }

    // wl-copy forks and keeps serving it, so it outlives the launcher
    function copy(line) {
        if (typeof line !== "string") return
        const id = root.idOf(line)
        if (!/^\d+$/.test(id)) return

        const info = root.imageInfo(line)
        const type = info ? ["--type", "image/" + info.format]
            : root.textOf(line).startsWith("file://") ? ["--type", "text/uri-list"]
            : []
        Quickshell.execDetached(["sh", "-c", 'id="$1"; shift; cliphist decode "$id" | wl-copy "$@"', "sh", id].concat(type))
    }

    // Gone from the list right away; the database watch catches up
    function remove(line) {
        const h = root.history
        const i = h.lines.indexOf(line)
        if (i < 0) return

        root.history = {
            lines: h.lines.filter((_, n) => n !== i),
            search: h.search.filter((_, n) => n !== i)
        }
        Quickshell.execDetached(["sh", "-c", 'printf "%s\\n" "$1" | cliphist delete', "sh", line])
    }

    // At startup and when the view opens; the database watch covers the rest
    function refresh() {
        if (listProc.running) root._relist = true
        else listProc.running = true
    }

    property bool _relist: false
    property string _listed: "\n" // last applied `cliphist list` output

    Process {
        id: listProc
        command: ["cliphist", "list"]
        stdout: StdioCollector { id: listOut }
        stderr: StdioCollector { id: listErr }

        onExited: code => {
            if (code === 0) root._apply(listOut.text)
            // No database until something is copied
            else if (listErr.text.includes("store something first")) root._apply("")
            else console.warn("[clipboard] cliphist list failed:", listErr.text.trim())

            if (root._relist) {
                root._relist = false
                Qt.callLater(root.refresh)
            }
        }
    }

    // Copies write in bursts, so changes are batched
    FileView {
        path: root.dbPath
        preload: false
        watchChanges: true
        printErrors: false
        onFileChanged: refreshDebounce.restart()
    }

    Timer {
        id: refreshDebounce
        interval: 250
        onTriggered: root.refresh()
    }

    function _apply(text) {
        if (text === root._listed) return
        root._listed = text

        const lines = []
        const search = []
        const images = []
        for (const line of text.split("\n")) {
            const tab = line.indexOf("\t")
            if (tab < 0) continue
            lines.push(line)

            const info = root.imageInfo(line)
            if (info) {
                search.push("image " + info.format + " " + info.width + "x" + info.height)
                images.push({ id: line.slice(0, tab), name: root._thumbName(line.slice(0, tab), info) })
            } else {
                search.push(line.slice(tab + 1).toLowerCase())
            }
        }

        root.history = { lines: lines, search: search }
        root._syncThumbs(images)
        root._ids = lines.map(l => root.idOf(l))
        root._listedOnce = true
        root._track()
    }

    // cliphist keeps no dates, so entries age from when the shell first saw them: id -> ms
    property var _ids: []
    property bool _listedOnce: false
    property var _seen: ({})
    property bool _seenLoaded: false

    function _track() {
        // Both needed, or an empty list would drop the saved ages
        if (!root._seenLoaded || !root._listedOnce) return
        const now = Date.now()
        const seen = {}
        let added = false
        for (const id of root._ids) {
            if (root._seen[id] === undefined) added = true
            seen[id] = root._seen[id] ?? now
        }
        if (added || Object.keys(seen).length !== Object.keys(root._seen).length) {
            root._seen = seen
            seenStore.setText(JSON.stringify(seen))
        }
        root._prune()
    }

    function _prune() {
        const c = SettingsData.s.clipboard
        if (!c.autoDelete || !root._seenLoaded || !root._listedOnce || pruneProc.running) return
        const cutoff = Date.now() - Math.max(1, c.maxAgeDays) * 86400000
        const old = root._ids.filter(id => root._seen[id] < cutoff)
        if (old.length === 0) return
        pruneProc.command = ["sh", "-c", 'printf "%s\\t\\n" "$@" | cliphist delete', "sh"].concat(old)
        pruneProc.running = true
    }

    // The database watch picks up the deletion
    Process {
        id: pruneProc
        stderr: StdioCollector { id: pruneErr }
        onExited: code => { if (code !== 0) console.warn("[clipboard] cliphist delete failed:", pruneErr.text.trim()) }
    }

    FileView {
        id: seenStore
        path: Quickshell.env("HOME") + "/.local/state/lis/clipboard-ages.json"
        blockWrites: true
        printErrors: false

        onLoaded: root._loadSeen(text())
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound) root._loadSeen("{}")
            else console.warn("[clipboard] can't read clipboard-ages.json:", FileViewError.toString(error))
        }
    }

    function _loadSeen(text) {
        try {
            const parsed = JSON.parse(text)
            root._seen = parsed && typeof parsed === "object" && !Array.isArray(parsed) ? parsed : {}
        } catch (e) {
            root._seen = {}
        }
        root._seenLoaded = true
        root._track()
    }

    // Debounced, so dragging the slider past a lower age doesn't delete on the way
    readonly property string _pruneKey: SettingsData.s.clipboard.autoDelete + "/" + SettingsData.s.clipboard.maxAgeDays
    on_PruneKeyChanged: pruneDelay.restart()

    Timer {
        id: pruneDelay
        interval: 3000
        onTriggered: root._prune()
    }

    Timer {
        interval: 3600000
        repeat: true
        running: SettingsData.s.clipboard.autoDelete
        onTriggered: root._prune()
    }

    // Includes the size, so a reused id can't pick up a stale thumbnail
    function _thumbName(id, info) {
        return id + "-" + info.width + "x" + info.height + ".png"
    }

    property string _thumbSet: "\n" // image entries last synced
    property var _thumbJob: []
    property bool _thumbRerun: false
    property var _thumbsSeen: ({}) // reported by the running job

    function _syncThumbs(images) {
        const key = images.map(e => e.name).join("/")
        if (key === root._thumbSet) return
        root._thumbSet = key
        root._thumbJob = images

        if (thumbProc.running) root._thumbRerun = true
        else root._startThumbs()
    }

    function _startThumbs() {
        const args = []
        for (const e of root._thumbJob) args.push(e.id, e.name)
        root._thumbsSeen = {}
        thumbProc.command = ["nice", "-n", "10", "bash", "-c", root._thumbScript, "lis-clipthumbs", root.thumbDir].concat(args)
        thumbProc.running = true
    }

    function _publishThumbs() {
        root.thumbs = Object.assign({}, root.thumbs, root._thumbsSeen)
    }

    function _sameThumbs(map) {
        const keys = Object.keys(map)
        if (keys.length !== Object.keys(root.thumbs).length) return false
        return keys.every(k => root.thumbs[k] === map[k])
    }

    // Args: dir, then id/name pairs; makes missing thumbnails, prints "OK <id> <name>", deletes stale ones
    readonly property string _thumbScript: `
dir="$1"; shift
mkdir -p "$dir" || exit 1
vips=$(command -v vipsthumbnail)
im=$(command -v magick || command -v convert)
declare -A keep
while [ $# -ge 2 ]; do
    id="$1"; name="$2"; shift 2
    keep[$name]=1
    out="$dir/$name"
    if [ ! -s "$out" ]; then
        tmp="$dir/tmp-$$-$name"
        { [ -n "$vips" ] && cliphist decode "$id" | "$vips" stdin --size '192x120>' -o "$tmp" 2>/dev/null && [ -s "$tmp" ]; } ||
        { [ -n "$im" ] && cliphist decode "$id" | "$im" '-[0]' -auto-orient -thumbnail '192x120>' -strip "png:$tmp" 2>/dev/null && [ -s "$tmp" ]; } ||
        cliphist decode "$id" > "$tmp" # no thumbnailer: the view downscales the original
        if [ -s "$tmp" ]; then
            mv -f "$tmp" "$out"
        else
            rm -f "$tmp"
            continue
        fi
    fi
    echo "OK $id $name"
done
shopt -s nullglob
for f in "$dir"/*; do
    n="\${f##*/}"
    [ -n "\${keep[$n]}" ] || rm -f "$f"
done
`

    Process {
        id: thumbProc
        stdout: SplitParser {
            onRead: line => {
                const m = line.match(/^OK (\d+) (\S+)$/)
                if (!m) return
                const url = "file://" + root.thumbDir + "/" + m[2]
                root._thumbsSeen[m[1]] = url
                // Show new thumbnails as they're made
                if (root.thumbs[m[1]] !== url) Qt.callLater(root._publishThumbs)
            }
        }

        onExited: {
            // Exactly this job's set, so deleted entries' thumbnails go
            if (!root._sameThumbs(root._thumbsSeen)) root.thumbs = root._thumbsSeen
            if (root._thumbRerun) {
                root._thumbRerun = false
                Qt.callLater(root._startThumbs)
            }
        }
    }
}
