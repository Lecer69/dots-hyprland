pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Video wallpapers: one mpvpaper per screen, started again on a hot reload or a new video
Singleton {
    id: root

    // Screen name -> video path
    property var paths: ({})

    readonly property string file: Quickshell.env("HOME") + "/.config/lis/video-wallpapers.json"
    // mpv's own options; paused while the video is covered, so a fullscreen window costs nothing
    readonly property string mpvOptions: "no-audio loop hwdec=auto-safe"

    readonly property string stillDir: Quickshell.env("HOME") + "/.cache/lis/video-stills"
    // Video path -> a frame of it, for thumbnails, the blurred lock and the panel backdrop
    property var stills: ({})

    function pathFor(name: string): string {
        return root.paths[name] ?? "";
    }

    function stillFor(name: string): string {
        return root.stills[root.pathFor(name)] ?? "";
    }

    function _stillPath(video: string): string {
        let h = 0;
        for (let i = 0; i < video.length; i++)
            h = (h * 31 + video.charCodeAt(i)) >>> 0;
        return root.stillDir + "/" + h.toString(16) + ".jpg";
    }

    // Made once per video
    function _makeStills(): void {
        for (const video of Object.values(root.paths)) {
            if (root.stills[video])
                continue;
            const still = root._stillPath(video);
            const proc = stillMaker.createObject(root, { video: video, still: still });
            proc.running = true;
        }
    }

    Component {
        id: stillMaker

        Process {
            required property string video
            required property string still

            command: ["sh", "-c", 'mkdir -p "$(dirname "$2")" && { [ -s "$2" ] || ffmpeg -loglevel error -y -ss 1 -i "$1" -frames:v 1 -q:v 3 "$2" </dev/null; } && [ -s "$2" ]', "sh", video, still]
            onExited: code => {
                if (code === 0)
                    root.stills = Object.assign({}, root.stills, { [video]: still });
                destroy();
            }
        }
    }

    function set(name: string, path: string): void {
        const next = Object.assign({}, root.paths);
        if (path === "")
            delete next[name];
        else
            next[name] = path;
        root.paths = next;
        view.setText(JSON.stringify(next, null, 2) + "\n");
        root._makeStills();
        root.restart();
    }

    // One process per screen; left alone when the same ones already run, as after a hot reload
    function restart(): void {
        const args = [];
        for (const name of Object.keys(root.paths))
            args.push(name, root.paths[name]);
        Quickshell.execDetached(["sh", "-c", `
opts=$1; shift
running=$(pgrep -x mpvpaper -a | cut -d" " -f2- | sort)
wanted=$(while [ "$#" -ge 2 ]; do printf 'mpvpaper -p -a MAX -o %s -- %s %s\n' "$opts" "$1" "$2"; shift 2; done | sort)
[ "$running" = "$wanted" ] && exit 0
pkill -x mpvpaper
while [ "$#" -ge 2 ]; do
    setsid -f mpvpaper -p -a MAX -o "$opts" -- "$1" "$2" </dev/null >/dev/null 2>&1
    shift 2
done
`, "sh", root.mpvOptions, ...args]);
    }

    FileView {
        id: view

        path: root.file
        printErrors: false
    }

    Component.onCompleted: {
        view.waitForJob();
        try {
            root.paths = JSON.parse(view.text() || "{}") ?? {};
        } catch (e) {
            root.paths = {};
        }
        root._makeStills();
        if (Object.keys(root.paths).length > 0)
            root.restart();
    }
}
