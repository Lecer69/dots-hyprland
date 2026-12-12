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
    property bool active: true

    readonly property var configuredDns: details?.configuredDns ?? []
    readonly property var effectiveDns: details?.dns ?? []
    readonly property string effectiveText: root.effectiveDns.length > 0 ? root.effectiveDns.join(", ") : "—"
    property bool manual: false
    // Keeps a refresh from overwriting the form while it's being filled in
    property bool _editing: false
    property string statusText: ""
    property bool statusError: false

    spacing: 16
    visible: details !== null && details.ip !== ""

    onDetailsChanged: {
        root._editing = false;
        root.statusText = "";
        root.statusError = false;
        root.syncFromDetails();
    }

    onActiveChanged: {
        root._editing = false;
        root.statusText = "";
        root.statusError = false;
        root.syncFromDetails();
    }

    Connections {
        target: root.details

        function onRefreshed() {
            root.syncFromDetails();
        }
    }

    function validIpv4(value: string): bool {
        const parts = value.split(".");
        if (parts.length !== 4) return false;
        return parts.every(p => /^(0|[1-9]\d{0,2})$/.test(p) && Number(p) <= 255);
    }

    function validationError(): string {
        const primary = primaryField.text.trim();
        const secondary = secondaryField.text.trim();
        if (primary === "") return "Enter a primary DNS server.";
        if (!root.validIpv4(primary)) return "Primary DNS isn't a valid IPv4 address.";
        if (secondary !== "" && !root.validIpv4(secondary)) return "Secondary DNS isn't a valid IPv4 address.";
        if (secondary !== "" && secondary === primary) return "Primary and secondary can't be the same.";
        return "";
    }

    function setField(field: var, value: string): void {
        field.text = value;
        field.original = value;
    }

    // What's set on the connection, or what it got from DHCP when nothing is
    function fillFields(): void {
        if (primaryField.activeFocus || secondaryField.activeFocus) return;
        const configured = root.configuredDns;
        const source = configured.length > 0 ? configured : root.effectiveDns;
        root.setField(primaryField, source[0] ?? "");
        root.setField(secondaryField, source[1] ?? "");
    }

    function syncFromDetails(): void {
        if (!root.details || root._editing) return;
        root.manual = root.details.ignoreAutoDns;
        manualToggle.checked = root.manual;
        root.fillFields();
    }

    function setManual(value: bool): void {
        root.manual = value;
        manualToggle.checked = value;
        root.statusText = "";
        root.statusError = false;
        if (value) {
            root._editing = true;
            root.fillFields();
        } else {
            root._editing = false;
            root.applyAutomatic();
        }
    }

    function applyManual(): void {
        const error = root.validationError();
        if (error !== "") {
            root.statusText = error;
            root.statusError = true;
            return;
        }
        const servers = [primaryField.text.trim(), secondaryField.text.trim()].filter(v => v !== "");
        root.modify(["ipv4.dns", servers.join(" "), "ipv4.ignore-auto-dns", "yes"]);
    }

    function applyAutomatic(): void {
        root.modify(["ipv4.dns", "", "ipv4.ignore-auto-dns", "no"]);
    }

    function modify(args: var): void {
        if (root.connection === "") {
            root.statusText = "No connection to edit.";
            root.statusError = true;
            return;
        }
        if (setter.running) return;
        root.statusText = "";
        root.statusError = false;
        setter.command = ["nmcli", "connection", "modify", root.connection].concat(args);
        setter.running = true;
    }

    Process {
        id: setter

        // Only prints when something went wrong
        stderr: StdioCollector {
            onStreamFinished: {
                const error = text.trim();
                if (error !== "") {
                    root.statusText = "Couldn't save the DNS settings.";
                    root.statusError = true;
                    root._editing = root.manual && root.active;
                    WarningState.show("Couldn't set the DNS: " + error);
                } else {
                    root.statusText = "Saved";
                    root.statusError = false;
                    root._editing = false;
                }
                root.details?.refresh();
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4

        Text {
            text: "Connection"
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
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: "DNS"
            color: Theme.textDim
            font.pixelSize: 12
            font.weight: Font.Medium
        }

        InfoRow {
            Layout.fillWidth: true
            label: "In use"
            value: root.effectiveText
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.fillWidth: true
                text: "Manual DNS"
                color: Theme.text
                font.pixelSize: 12
            }

            ToggleSwitch {
                id: manualToggle

                checked: root.manual
                enabled: !setter.running
                onToggled: v => root.setManual(v)
            }
        }

        RowLayout {
            visible: root.manual
            Layout.fillWidth: true
            spacing: 6

            TextBox {
                id: primaryField

                Layout.fillWidth: true
                placeholder: "Primary DNS"
                onAccepted: root.applyManual()
            }

            TextBox {
                id: secondaryField

                Layout.fillWidth: true
                placeholder: "Secondary DNS"
                onAccepted: root.applyManual()
            }
        }

        Text {
            visible: text !== ""
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: root.statusText
            color: root.statusError ? Theme.adapt("#e06c6c") : Theme.textDim
            font.pixelSize: 12
        }

        RowLayout {
            visible: root.manual
            Layout.fillWidth: true
            spacing: 6

            Item {
                Layout.fillWidth: true
            }

            PanelButton {
                text: "Apply"
                enabled: root.connection !== "" && !setter.running
                onClicked: root.applyManual()
            }

            PanelButton {
                text: "Reset"
                enabled: root.connection !== "" && !setter.running
                onClicked: root.setManual(false)
            }
        }

        Text {
            visible: !root.manual
            Layout.fillWidth: true
            text: "Servers come from the network."
            color: Theme.textDim
            font.pixelSize: 12
        }
    }
}
