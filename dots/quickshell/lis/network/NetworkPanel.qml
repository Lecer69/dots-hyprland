import QtQuick
import QtQuick.Layouts
import Quickshell.Networking
import Quickshell.Io
import qs.common
import qs.settings.components
import qs.tools

PanelFrame {
    id: root

    property bool shown: false

    readonly property var wiredDevices: Networking.devices.values.filter(d => d.type === DeviceType.Wired)
    readonly property var wifiDevices: Networking.devices.values.filter(d => d.type === DeviceType.Wifi)

    property string expandedName: ""
    // Null while the prompt is closed
    property var passwordTarget: null
    property var wifiNetworks: []
    property string _networkOrder: ""

    // Connected, saved, then strongest; signal is bucketed so the list doesn't jitter
    readonly property var _sortedNetworks: {
        const all = []
        for (const device of root.wifiDevices) {
            for (const network of device.networks.values) {
                if (network.name !== "") all.push(network)
            }
        }
        return all.sort((a, b) => (b.connected - a.connected)
            || (b.known - a.known)
            || (Math.round(b.signalStrength * 5) - Math.round(a.signalStrength * 5))
            || a.name.localeCompare(b.name))
    }

    // The connected Wi-Fi network, which changes when switching between saved ones
    readonly property string connectedWifi: {
        const network = root._sortedNetworks.find(n => n.connected)
        return network ? network.name : ""
    }

    readonly property string statusText: {
        let text = "Disconnected"
        if (root.wiredDevices.some(d => d.connected)) {
            text = "Ethernet"
        } else {
            const wifi = root._sortedNetworks.find(n => n.connected)
            if (wifi) text = wifi.name
        }
        if (Networking.connectivity === NetworkConnectivity.Limited) text += " · Limited"
        else if (Networking.connectivity === NetworkConnectivity.Portal) text += " · Sign-in required"
        return text
    }

    // Only when the order changes, so rows aren't rebuilt on every update
    function syncNetworks(): void {
        const order = root._sortedNetworks.map(n => n.name).join("\n")
        if (order === root._networkOrder) return
        root._networkOrder = order
        root.wifiNetworks = root._sortedNetworks
    }

    function updateScanning(): void {
        for (const device of root.wifiDevices)
            device.scannerEnabled = root.shown
    }

    function submitPassword(): void {
        if (!root.passwordTarget || passwordInput.text === "") return
        root.passwordTarget.connectWithPsk(passwordInput.text)
        root.passwordTarget = null
    }

    on_SortedNetworksChanged: syncNetworks()
    onWifiDevicesChanged: updateScanning()
    onPasswordTargetChanged: {
        passwordInput.text = ""
        if (root.passwordTarget) passwordInput.focusEnd()
    }
    Component.onCompleted: syncNetworks()

    title: "Network"
    subtitle: root.statusText
    implicitHeight: headerHeight + 8 + content.implicitHeight + 24

    readonly property var activeDevice: root.wiredDevices.find(d => d.connected)
        ?? root.wifiDevices.find(d => d.connected)
        ?? null

    // What NetworkManager calls the connection, for editing its DNS
    property string connectionName: ""

    function readConnectionName(): void {
        if (!root.activeDevice) {
            root.connectionName = "";
            return;
        }
        nameReader.command = ["nmcli", "-t", "-f", "GENERAL.CONNECTION", "device", "show", root.activeDevice.name];
        nameReader.running = true;
    }

    onActiveDeviceChanged: readConnectionName()
    onConnectedWifiChanged: {
        if (root.activeDevice?.type === DeviceType.Wifi) readConnectionName();
    }
    onShownChanged: {
        updateScanning()
        if (!root.shown) {
            root.expandedName = ""
            root.passwordTarget = null
        } else {
            readConnectionName();
            ipInfo.refresh();
        }
    }

    IpDetails {
        id: ipInfo

        device: root.activeDevice?.name ?? ""
        active: root.shown
        detailed: root.shown
    }

    Process {
        id: nameReader

        stdout: StdioCollector {
            onStreamFinished: {
                const line = text.split("\n").find(l => l.startsWith("GENERAL.CONNECTION:"));
                root.connectionName = line ? line.substring(line.indexOf(":") + 1).trim() : "";
            }
        }
    }

    Flickable {
        id: scroll

        anchors.fill: parent
        contentWidth: width
        contentHeight: content.implicitHeight + 32
        interactive: contentHeight > height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick

        ColumnLayout {
            id: content

            x: 24
            y: 8
            width: scroll.width - 48
            spacing: 20

            ColumnLayout {
                visible: root.wiredDevices.length > 0 || root.wifiDevices.length > 0
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "Traffic"
                    color: Theme.textDim
                    font.pixelSize: 12
                    font.weight: Font.Medium
                }

                InfoRow {
                    Layout.fillWidth: true
                    label: "Usage"
                    value: "↓ " + Format.rate(NetworkUsage.downRate) + "   ↑ " + Format.rate(NetworkUsage.upRate)
                }

                NetworkGraph {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 72
                    active: root.shown
                }
            }

            NetworkDetails {
                Layout.fillWidth: true
                details: root.activeDevice ? ipInfo : null
                connection: root.connectionName
                active: root.shown
            }

            ColumnLayout {
                visible: root.wiredDevices.length > 0
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "Wired"
                    color: Theme.textDim
                    font.pixelSize: 12
                    font.weight: Font.Medium
                }

                Repeater {
                    model: root.wiredDevices

                    WiredDeviceItem {
                        required property var modelData

                        Layout.fillWidth: true
                        device: modelData
                        panelShown: root.shown
                        details: root.activeDevice === modelData ? ipInfo : null
                    }
                }
            }

            ColumnLayout {
                visible: root.wifiDevices.length > 0
                Layout.fillWidth: true
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        Layout.fillWidth: true
                        text: "Wi-Fi"
                        color: Theme.textDim
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }

                    ToggleSwitch {
                        id: wifiToggle

                        visible: Networking.wifiHardwareEnabled
                        checked: Networking.wifiEnabled
                        onToggled: v => {
                            Networking.wifiEnabled = v
                            wifiToggle.checked = Qt.binding(() => Networking.wifiEnabled)
                        }
                    }
                }

                Text {
                    visible: text !== ""
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    color: Theme.textDim
                    font.pixelSize: 13
                    text: {
                        if (!Networking.wifiHardwareEnabled) return "Wi-Fi is turned off by a hardware switch"
                        if (!Networking.wifiEnabled) return "Wi-Fi is off"
                        if (root.wifiNetworks.length === 0) return "Searching for networks…"
                        return ""
                    }
                }

                // For a secured network that isn't saved yet
                Rectangle {
                    visible: root.passwordTarget !== null
                    Layout.fillWidth: true
                    implicitHeight: prompt.implicitHeight + 24
                    radius: 8
                    color: Theme.hover

                    ColumnLayout {
                        id: prompt

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 12
                        spacing: 10

                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: "Password for " + (root.passwordTarget ? root.passwordTarget.name : "")
                            color: Theme.text
                            font.pixelSize: 13
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            TextBox {
                                id: passwordInput

                                Layout.fillWidth: true
                                placeholder: "Password"
                                echoMode: TextInput.Password
                                onAccepted: root.submitPassword()
                            }

                            PanelButton {
                                text: "Cancel"
                                onClicked: root.passwordTarget = null
                            }

                            PanelButton {
                                text: "Connect"
                                onClicked: root.submitPassword()
                            }
                        }
                    }
                }

                Flickable {
                    id: wifiList

                    visible: Networking.wifiEnabled && root.wifiNetworks.length > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(wifiColumn.implicitHeight, 360)
                    contentHeight: wifiColumn.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Column {
                        id: wifiColumn

                        width: wifiList.width
                        spacing: 2

                        Repeater {
                            model: root.wifiNetworks

                            WifiNetworkItem {
                                required property var modelData

                                width: wifiColumn.width
                                network: modelData
                                expanded: root.expandedName === modelData.name
                                onToggleRequested: root.expandedName = expanded ? "" : modelData.name
                                onPasswordRequested: root.passwordTarget = modelData
                            }
                        }
                    }
                }
            }

            Text {
                visible: root.wiredDevices.length === 0 && root.wifiDevices.length === 0
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: "No network devices"
                color: Theme.textDim
                font.pixelSize: 13
            }
        }
    }
}
