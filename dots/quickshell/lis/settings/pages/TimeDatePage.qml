import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.settings.components
import qs.settings.data
import qs.common

ScrollView {
    id: root
    clip: true
    contentWidth: availableWidth

    // Date & time state, read from the system
    property var info: ({})
    property date now: new Date()

    // Changing the time zone and network time
    property var zones: []
    property bool picking: false
    property string pendingZone: ""
    property string status: ""
    property bool ntpBusy: false
    property bool ntpPending: false

    // Read each time the page shows
    readonly property bool open: visible && (QsWindow.window?.visible ?? false)
    onOpenChanged: if (open) {
        reader.running = true
        root.pendingZone = ""
        root.status = ""
    }

    function ingest(text: string): void {
        const info = {}
        for (const line of text.split("\n")) {
            const space = line.indexOf(" ")
            if (space <= 0)
                continue
            info[line.slice(0, space)] = line.slice(space + 1).trim()
        }
        root.info = info
    }

    function togglePicker(): void {
        root.picking = !root.picking;
        if (root.picking) {
            if (root.zones.length === 0)
                zoneReader.running = true;
            picker.open();
        }
    }

    function closePicker(): void {
        root.picking = false;
        root.forceActiveFocus();
    }

    function applyZone(): void {
        root.status = "Setting " + root.pendingZone + "…";
        zoneSetter.command = ["pkexec", "timedatectl", "set-timezone", root.pendingZone];
        zoneSetter.running = true;
    }

    function setNtp(v: bool): void {
        root.ntpBusy = true;
        root.ntpPending = v;
        ntpSetter.command = ["pkexec", "timedatectl", "set-ntp", v ? "true" : "false"];
        ntpSetter.running = true;
    }

    // The current time zone and network time state, one "key value" per line
    Process {
        id: reader

        command: ["sh", "-c",
            "tz=$(readlink -f /etc/localtime); echo tz ${tz##*/zoneinfo/}; echo ntp $(timedatectl show -p NTP --value 2>/dev/null)"]

        stdout: StdioCollector {
            onStreamFinished: root.ingest(text)
        }
    }

    // The zone list for the picker, fetched the first time it opens
    Process {
        id: zoneReader

        command: ["timedatectl", "list-timezones"]

        stdout: StdioCollector {
            onStreamFinished: root.zones = text.split("\n").filter(z => z !== "")
        }
    }

    // pkexec exits 126 when dismissed, 127 when not allowed
    Process {
        id: zoneSetter

        property string zone: ""

        stderr: StdioCollector {
            id: zoneSetterErrors
        }

        onExited: code => {
            if (code === 0) {
                root.status = ""
                root.pendingZone = ""
                reader.running = true
            } else if (code === 126 || code === 127)
                root.status = "Cancelled, nothing changed"
            else {
                root.status = "Couldn't set the time zone"
                console.warn("[TimeDate]", zoneSetterErrors.text.trim())
            }
        }
    }

    Process {
        id: ntpSetter

        stderr: StdioCollector {
            id: ntpSetterErrors
        }

        onExited: code => {
            root.ntpBusy = false
            if (code !== 0 && code !== 126 && code !== 127)
                console.warn("[TimeDate]", ntpSetterErrors.text.trim())
            // The toggle shows the real state once the reader reports back
            reader.running = true
        }
    }

    // Keeps the Time row ticking while the page shows
    Timer {
        interval: 1000
        running: root.open
        repeat: true
        triggeredOnStart: true
        onTriggered: root.now = new Date()
    }

    ColumnLayout {
        width: root.availableWidth
        spacing: 0

        Item { height: 16 }
        SectionHeader { title: "Clock" }

        ValueRow {
            label: "Time"
            value: Qt.formatDateTime(root.now, "ddd dd MMM yyyy · hh:mm AP")
        }
        SettingRow {
            label: "Clock Offset"
            description: "Minutes added to displayed clocks; system time is unchanged"
            IntSlider {
                from: -720; to: 840; stepSize: 15; suffix: " min"
                value: SettingsData.s.general.clockOffset
                onChanged: v => SettingsData.s.general.clockOffset = v
            }
        }
        ValueRow { label: "Time Zone"; value: root.info.tz ?? "" }
        SettingRow {
            label: "Network Time"
            description: "Keeps the clock accurate from the internet"
            ToggleSwitch {
                checked: root.ntpBusy ? root.ntpPending : root.info.ntp === "yes"
                enabled: !root.ntpBusy && root.info.ntp !== undefined
                onToggled: v => {
                    root.setNtp(v)
                    // flip() replaced the binding, and the reader reports the real state later
                    checked = Qt.binding(() => root.ntpBusy ? root.ntpPending : root.info.ntp === "yes")
                }
            }
        }

        Item { height: 16 }
        SectionHeader { title: "Time Zone" }

        SettingRow {
            label: "Change Time Zone"
            description: root.status !== "" ? root.status
                : root.pendingZone !== "" ? "Selected " + root.pendingZone + ", Apply sets it"
                : "Applies system-wide · asks for your password"
            Row {
                spacing: 6

                PanelButton {
                    text: root.picking ? "Cancel" : "Change…"
                    onClicked: root.togglePicker()
                }
                PanelButton {
                    visible: !root.picking && root.pendingZone !== ""
                    text: "Apply"
                    enabled: root.pendingZone !== root.info.tz && !zoneSetter.running
                    onClicked: root.applyZone()
                }
            }
        }
        TimeZonePicker {
            id: picker

            Layout.fillWidth: true
            Layout.bottomMargin: 8
            visible: root.picking
            zones: root.zones
            onClosed: root.closePicker()
            onPicked: zone => {
                root.pendingZone = zone;
                root.closePicker();
            }
        }

        Item { height: 16 }
    }
}
