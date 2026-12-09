pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// A VPN tunnel up, or a local proxy listening on 10808 (Xray, v2ray, ...)
Singleton {
    id: root

    readonly property bool tunnel: root._tunnel
    readonly property bool proxy: root._tcp || root._tcp6
    readonly property bool active: root.tunnel || root.proxy

    property bool _tunnel: false
    property bool _tcp: false
    property bool _tcp6: false

    function _readDev(text) {
        for (const line of text.split("\n")) {
            const colon = line.indexOf(":")
            if (colon < 0)
                continue
            if (/^(tun|tap|wg|tailscale|zt)/.test(line.slice(0, colon).trim())) {
                root._tunnel = true
                return
            }
        }
        root._tunnel = false
    }

    function _readTcp(text) {
        for (const line of text.split("\n")) {
            const fields = line.trim().split(/\s+/)
            // sl local_address rem_address st
            if (fields.length < 4 || fields[3].toUpperCase() !== "0A")
                continue
            const local = fields[1]
            if (local.slice(local.lastIndexOf(":") + 1).toUpperCase() === "2A38")
                return true
        }
        return false
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        onTriggered: {
            dev.reload()
            tcp.reload()
            tcp6.reload()
        }
    }

    FileView {
        id: dev
        path: "/proc/net/dev"
        printErrors: false
        onLoaded: root._readDev(text())
    }

    FileView {
        id: tcp
        path: "/proc/net/tcp"
        printErrors: false
        onLoaded: root._tcp = root._readTcp(text())
    }

    FileView {
        id: tcp6
        path: "/proc/net/tcp6"
        printErrors: false
        onLoaded: root._tcp6 = root._readTcp(text())
    }
}
