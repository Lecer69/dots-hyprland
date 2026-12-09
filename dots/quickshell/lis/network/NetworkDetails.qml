import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.common
import qs.settings.components
import qs.warning

// The connection's IPv4 details, with its DNS servers editable
ColumnLayout {
    id: root

    property var details: null
    property string connection: ""

    readonly property string primaryDns: details?.configuredDns[0] ?? ""
    readonly property string secondaryDns: details?.configuredDns[1] ?? ""

    function apply(primary: string, secondary: string): void {
        if (root.connection === "")
            return;
        const dns = [primary.trim(), secondary.trim()].filter(v => v !== "");
        setter.command = ["nmcli", "connection", "modify", root.connection, "ipv4.dns", dns.join(" ")];
        setter.running = true;
    }

    spacing: 4
    visible: details !== null && details.ip !== ""

    Text {
        text: "IPv4"
        color: Theme.textDim
        font.pixelSize: 12
        font.weight: Font.Medium
    }

    InfoRow {
        Layout.fillWidth: true
        label: "IP address"
        value: root.details?.ip ?? ""
    }
    InfoRow {
        Layout.fillWidth: true
        label: "Subnet mask"
        value: root.details?.netmask ?? ""
    }
    InfoRow {
        Layout.fillWidth: true
        label: "Gateway"
        value: root.details?.gateway ?? ""
    }
    InfoRow {
        Layout.fillWidth: true
        label: "DNS"
        value: (root.details?.dns ?? []).join(", ")
    }

    Item { implicitHeight: 4 }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        TextBox {
            id: primary

            Layout.fillWidth: true
            placeholder: "Primary DNS"
            text: root.primaryDns
            original: root.primaryDns
            onAccepted: root.apply(primary.text, secondary.text)
        }

        TextBox {
            id: secondary

            Layout.fillWidth: true
            placeholder: "Secondary DNS"
            text: root.secondaryDns
            original: root.secondaryDns
            onAccepted: root.apply(primary.text, secondary.text)
        }

        PanelButton {
            enabled: primary.text.trim() !== "" || secondary.text.trim() !== ""
            text: "Automatic"
            onClicked: {
                primary.text = "";
                secondary.text = "";
                root.apply("", "");
            }
        }
    }

    Process {
        id: setter

        // Only prints when something went wrong
        stderr: StdioCollector {
            onStreamFinished: {
                const error = text.trim();
                if (error !== "")
                    WarningState.show("Couldn't set the DNS: " + error);
                root.details?.refresh();
            }
        }
    }
}
