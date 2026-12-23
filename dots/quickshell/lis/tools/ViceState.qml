pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Vice's daemon over its local control socket; actions go through the CLI
Singleton {
    id: root

    property bool running: false
    property bool ready: false
    property bool sessionActive: false
    property int clipCount: 0
    property string output: ""
    property string localUrl: ""
    property string message: ""
    property bool messageIsError: false
    property bool starting: false
    property bool clipping: false

    property int _watchers: 0
    property bool _inFlight: false
    property bool _outputTried: false

    signal clipTriggered()

    function retain(): void {
        root._watchers += 1;
        if (root._watchers === 1)
            root.check();
    }

    function release(): void {
        root._watchers = Math.max(0, root._watchers - 1);
        if (root._watchers > 0)
            return;
        root._inFlight = false;
        statusTimeout.stop();
        socket.connected = false;
    }

    function check(): void {
        pidFile.reload();
    }

    function refresh(): void {
        if (root._inFlight)
            return;
        root._inFlight = true;
        socket.connected = true;
    }

    function _onLine(line: string): void {
        root._inFlight = false;
        statusTimeout.stop();
        try {
            const info = JSON.parse(line);
            root.running = info.running === true;
            root.ready = info.ready === true;
            root.sessionActive = info.session_active === true;
            root.clipCount = Number(info.clips) || 0;
            if (typeof info.output === "string")
                root.output = info.output;
            if (typeof info.local_url === "string")
                root.localUrl = info.local_url;
        } catch (e) {
            root.running = false;
            root.ready = false;
        }
        socket.connected = false;
    }

    function _offline(): void {
        root.running = false;
        root.ready = false;
    }

    function clip(seconds): void {
        if (root.clipping)
            return;
        root.message = "";
        root.messageIsError = false;
        root.clipping = true;
        clipProcess.command = seconds === null || seconds === undefined || seconds <= 0
            ? ["vice", "clip"] : ["vice", "clip", String(seconds)];
        clipProcess.running = true;
    }

    function start(): void {
        if (root.starting)
            return;
        root.starting = true;
        root.message = "";
        root.messageIsError = false;
        Quickshell.execDetached(["vice", "start", "--no-open-ui"]);
        startTimer.restart();
    }

    function stop(): void {
        if (stopProcess.running)
            return;
        root.message = "";
        root.messageIsError = false;
        stopProcess.running = true;
    }

    function openUi(): void {
        Quickshell.execDetached(["vice", "ui"]);
    }

    function openFolder(): void {
        if (root.output !== "")
            Quickshell.execDetached(["xdg-open", root.output]);
    }

    function resolveOutput(): void {
        if (root.output !== "" || root._outputTried || configProcess.running)
            return;
        root._outputTried = true;
        configProcess.running = true;
    }

    Timer {
        id: poll
        interval: 3000
        repeat: true
        running: root._watchers > 0
        onTriggered: root.check()
    }

    Timer {
        id: statusTimeout
        interval: 1500
        repeat: false
        onTriggered: {
            if (!root._inFlight)
                return;
            root._inFlight = false;
            root._offline();
            socket.connected = false;
        }
    }

    Timer {
        id: startTimer
        interval: 2000
        repeat: false
        onTriggered: {
            root.starting = false;
            root.check();
        }
    }

    FileView {
        id: pidFile
        path: "/tmp/vice/vice.pid"
        printErrors: false
        onLoaded: root.refresh()
        onLoadFailed: {
            root._inFlight = false;
            statusTimeout.stop();
            root._offline();
            socket.connected = false;
        }
    }

    Socket {
        id: socket
        path: "/tmp/vice/vice.sock"

        parser: SplitParser {
            onRead: line => root._onLine(line)
        }

        onConnectedChanged: {
            if (!socket.connected)
                return;
            root._inFlight = true;
            socket.write("status\n");
            statusTimeout.restart();
        }
        onError: error => {
            if (!root._inFlight)
                return;
            root._inFlight = false;
            statusTimeout.stop();
            root._offline();
        }
    }

    Process {
        id: clipProcess
        stdout: StdioCollector { id: clipOut }
        stderr: StdioCollector { id: clipErr }
        onExited: code => {
            root.clipping = false;
            if (code === 0) {
                root.message = clipOut.text.trim();
                root.messageIsError = false;
                root.clipTriggered();
            } else {
                root.message = clipErr.text.trim() || clipOut.text.trim() || "Couldn't save the clip";
                root.messageIsError = true;
            }
        }
    }

    Process {
        id: stopProcess
        command: ["vice", "stop"]
        stderr: StdioCollector { id: stopErr }
        onExited: code => {
            if (code === 0) {
                root.message = "";
                root.messageIsError = false;
                root._offline();
            } else {
                root.message = stopErr.text.trim() || "Couldn't stop Vice";
                root.messageIsError = true;
                root.check();
            }
        }
    }

    Process {
        id: configProcess
        command: ["vice", "config"]
        stdout: StdioCollector { id: configOut }
        onExited: code => {
            if (code !== 0)
                return;
            const match = configOut.text.match(/\[output\][\s\S]*?\ndirectory\s*=\s*"([^"]+)"/);
            if (match)
                root.output = match[1];
        }
    }
}
