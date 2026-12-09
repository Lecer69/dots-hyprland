import QtQuick
import Quickshell.Io

// A device's IPv4 details from NetworkManager (Quickshell.Networking only has the MAC)
Item {
    id: root

    property string device: ""
    property bool active: false

    // "192.168.1.102/24"
    property string address: ""
    property string gateway: ""
    property var dns: []
    // What the connection is set to, rather than what it got
    property var configuredDns: []
    property bool ignoreAutoDns: false
    // Runs when it has to read the configured values too
    property bool detailed: false

    signal refreshed

    readonly property string ip: address.split("/")[0]
    // "255.255.255.0" from the /24
    readonly property string netmask: {
        const bits = parseInt(address.split("/")[1] ?? "", 10);
        if (!(bits >= 0 && bits <= 32)) return "";
        let n = 0;
        for (let i = 0; i < 32; i++) n = (n << 1) | (i < bits ? 1 : 0);
        return [(n >>> 24) & 255, (n >>> 16) & 255, (n >>> 8) & 255, n & 255].join(".");
    }

    function refresh(): void {
        if (root.active && root.device !== "")
            probe.running = true;
    }

    onActiveChanged: refresh()
    onDeviceChanged: refresh()
    onDetailedChanged: refresh()
    Component.onCompleted: refresh()

    Process {
        id: probe

        command: ["nmcli", "-t", "-f", "IP4.ADDRESS,IP4.GATEWAY,IP4.DNS", "device", "show", root.device]

        stdout: StdioCollector {
            onStreamFinished: {
                let address = "";
                let gateway = "";
                let dns = [];
                for (const line of text.split("\n")) {
                    const at = line.indexOf(":");
                    if (at < 0) continue;
                    const key = line.substring(0, at);
                    const value = line.substring(at + 1).trim();
                    if (value === "") continue;
                    if (key.startsWith("IP4.ADDRESS")) address = value;
                    else if (key.startsWith("IP4.GATEWAY")) gateway = value;
                    else if (key.startsWith("IP4.DNS")) dns.push(value);
                }
                root.address = address;
                root.gateway = gateway;
                root.dns = dns;
                if (root.detailed) settings.running = true;
                else root.refreshed();
            }
        }
    }

    // The connection's own DNS, which "device show" only has once NetworkManager applied it
    Process {
        id: settings

        command: ["nmcli", "-t", "-f", "GENERAL.CONNECTION", "device", "show", root.device]

        stdout: StdioCollector {
            onStreamFinished: {
                const line = text.split("\n").find(l => l.startsWith("GENERAL.CONNECTION:"));
                const name = line ? line.substring(line.indexOf(":") + 1).trim() : "";
                if (name === "") {
                    root.refreshed();
                    return;
                }
                configured.command = ["nmcli", "-t", "-f", "ipv4.dns,ipv4.ignore-auto-dns", "connection", "show", name];
                configured.running = true;
            }
        }
    }

    Process {
        id: configured

        stdout: StdioCollector {
            onStreamFinished: {
                let dns = [];
                let ignore = false;
                for (const line of text.split("\n")) {
                    const at = line.indexOf(":");
                    if (at < 0) continue;
                    const key = line.substring(0, at);
                    const value = line.substring(at + 1).trim();
                    if (key === "ipv4.dns")
                        dns = value.split(/\s+/).filter(v => v !== "");
                    else if (key === "ipv4.ignore-auto-dns")
                        ignore = value === "yes";
                }
                root.configuredDns = dns;
                root.ignoreAutoDns = ignore;
                root.refreshed();
            }
        }
    }
}
