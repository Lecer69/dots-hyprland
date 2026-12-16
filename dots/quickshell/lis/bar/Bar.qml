import Quickshell
import QtQuick
import QtQuick.Layouts
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import qs.notification
import qs.tools
import qs.settings.data
import qs.media
import qs.common

PanelWindow {
    id: bar
    color: "transparent"
    WlrLayershell.namespace: "quickshell:bar"

    readonly property string position: SettingsData.s.bar.position === "bottom" ? "bottom" : "top"
    readonly property bool compact: bar.screen.height > bar.screen.width

    anchors {
        top: position === "top"
        bottom: position === "bottom"
        left: true
        right: true
    }

    implicitHeight: 36
    implicitWidth: 36

    readonly property bool autoHide: SettingsData.s.bar.hoverToReveal
    readonly property bool fullscreen: HyprlandData.hasFullscreen(bar.monitor?.activeWorkspace?.id ?? -1)
    readonly property bool canReveal: !bar.autoHide || !bar.fullscreen || SettingsData.s.bar.revealInFullscreen
    property bool hoverRevealed: false
    readonly property bool revealed: !bar.autoHide || bar.hoverRevealed

    exclusiveZone: bar.autoHide ? 0 : 29
    // Only the edge strip takes input while hidden
    mask: Region { item: hoverArea }
    onFullscreenChanged: if (bar.fullscreen && !SettingsData.s.bar.revealInFullscreen) bar.hoverRevealed = false
    onAutoHideChanged: if (bar.autoHide) bar.hoverRevealed = false

    Connections {
        target: SettingsData.s.bar

        function onRevealInFullscreenChanged() {
            if (bar.fullscreen && !SettingsData.s.bar.revealInFullscreen)
                bar.hoverRevealed = false
        }
    }

    property int pageSize: SettingsData.s.bar.workspaceNumbersPerMonitor[bar.screen?.name] ?? SettingsData.s.bar.workspaceNumbers
    property var monitor: Hyprland.monitorFor(bar.screen)
    property int currentWs: monitor?.activeWorkspace?.id ?? 1
    readonly property int blockFirst: WorkspaceBlocks.firstOf(bar.screen?.name ?? "")
    property int startWs: WorkspaceBlocks.pageOf(bar.screen?.name ?? "", currentWs, pageSize)

    readonly property bool onlyAccessibleWorkspaces: SettingsData.s.bar.onlyAccessibleWorkspaces
    readonly property string monitorName: bar.monitor?.name ?? ""

    function isSpecialWorkspace(name) {
        return (name ?? "").startsWith("special:")
    }

    property int pageStart: 1

    function rowFrom(start, asFree) {
        const taken = ({})
        for (const ws of Hyprland.workspaces.values) {
            // Ids below 1 are special workspaces; a new one has no monitor until activated
            if (ws.id >= 1 && ws.id !== asFree && ws.monitor && ws.monitor !== bar.monitor)
                taken[ws.id] = true
        }
        const ids = []
        for (let id = start; ids.length < bar.pageSize && id < start + 1000; ++id) {
            if (!taken[id])
                ids.push(id)
        }
        return ids
    }

    function updatePageStart() {
        const ws = bar.currentWs
        if (ws >= bar.pageStart && bar.rowFrom(bar.pageStart, ws).includes(ws))
            return

        let start = ws >= bar.blockFirst ? bar.blockFirst : 1
        for (let i = 0; i < 1000; ++i) {
            const row = bar.rowFrom(start, ws)
            if (row.length === 0 || row.includes(ws))
                break
            start = row[row.length - 1] + 1
        }
        bar.pageStart = start
    }

    onCurrentWsChanged: updatePageStart()
    onPageSizeChanged: updatePageStart()
    onAccessibleWorkspaceIdsChanged: updatePageStart()
    Component.onCompleted: {
        updatePageStart()
        bar.showTitle()
    }

    readonly property var accessibleWorkspaceIds: {
        if (!bar.onlyAccessibleWorkspaces)
            return []

        const ids = bar.rowFrom(bar.pageStart, -1)
        const active = bar.monitor?.activeWorkspace
        if (active && active.id >= 1 && !bar.isSpecialWorkspace(active.name) && !ids.includes(active.id))
            ids.push(active.id)
        return ids.sort((a, b) => a - b)
    }

    readonly property var workspaceModel: {
        if (bar.onlyAccessibleWorkspaces)
            return bar.accessibleWorkspaceIds
        const arr = []
        for (let i = 0; i < bar.pageSize; ++i)
            arr.push(bar.startWs + i)
        return arr
    }

    // This screen's window: the focused one if it's here, else the last focused on this workspace
    readonly property HyprlandToplevel screenToplevel: {
        const ws = bar.monitor?.activeWorkspace
        if (!ws)
            return null
        const active = Hyprland.activeToplevel
        if (active && active.workspace?.id === ws.id)
            return active
        const last = HyprlandData.windowList
            .filter(w => w.workspace?.id === ws.id && !w.hidden)
            .reduce((best, w) => !best || w.focusHistoryID < best.focusHistoryID ? w : best, null)
        return last ? Hyprland.toplevels.values.find(t => "0x" + t.address === last.address) ?? null : null
    }
    readonly property var screenClient: bar.screenToplevel ? HyprlandData.windowByAddress["0x" + bar.screenToplevel.address] : null
    readonly property bool activeMaximized: ((bar.screenClient?.fullscreen ?? 0) & 1) !== 0
    readonly property string liveTitle: bar.screenToplevel?.title ?? ("Desktop - Workspace " + (bar.monitor?.activeWorkspace?.id ?? "?"))
    property string shownTitle: ""
    property string shownAppId: ""
    // When the title or the window last changed, and when the workspace did
    property real _titleAt: 0
    property real _switchAt: 0

    function showTitle(): void {
        titleSettle.stop()
        bar.shownTitle = bar.liveTitle
        bar.shownAppId = bar.screenToplevel?.wayland?.appId ?? bar.screenClient?.class ?? ""
    }

    // XWayland windows retitle many times a second: they wait for a quiet second, Wayland ones show at once
    function titleChanged(): void {
        if (bar.screenClient?.xwayland !== true) {
            bar.showTitle()
            return
        }
        const now = Date.now()
        // The new workspace's window can come a moment after the switch
        if (now - bar._switchAt < 200) {
            bar.showTitle()
            return
        }
        const quiet = now - bar._titleAt >= titleSettle.interval
        bar._titleAt = now
        if (quiet)
            bar.showTitle()
        else
            titleSettle.restart()
    }

    readonly property int titleWorkspace: bar.monitor?.activeWorkspace?.id ?? -1
    onTitleWorkspaceChanged: {
        bar._switchAt = Date.now()
        bar._titleAt = 0
        bar.showTitle()
    }
    onLiveTitleChanged: bar.titleChanged()
    onScreenToplevelChanged: bar.titleChanged()

    Timer {
        id: titleSettle

        interval: 1000
        onTriggered: bar.showTitle()
    }

    property bool sidebarOpen: false
    signal sidebarRequested()

    MouseArea {
        id: hoverArea

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: bar.position === "top" ? parent.top : undefined
        anchors.bottom: bar.position === "bottom" ? parent.bottom : undefined
        // No edge to reach while a fullscreen window is up and reveal is off
        height: bar.revealed ? bar.height : (bar.canReveal ? (SettingsData.s.bar.hoverRegion ?? 4) : 0)
        hoverEnabled: true
        acceptedButtons: Qt.NoButton

        Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        onEntered: {
            hideTimer.stop()
            if (bar.autoHide && bar.canReveal)
                bar.hoverRevealed = true
        }
        onExited: if (bar.autoHide) hideTimer.restart()

        Timer {
            id: hideTimer
            interval: 300
            onTriggered: bar.hoverRevealed = false
        }

        Item {
            id: barContent

            width: bar.width
            height: bar.height
            clip: true
            y: bar.revealed ? 0 : (bar.position === "top" ? -bar.height : bar.height)

            Behavior on y { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

            Item {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8

                BarPill {
                    horizontalPadding: 8

                    x: 0
                    y: (parent.height - height) / 2

                    Grid {
                        rows: 1
                        columns: 0
                        horizontalItemAlignment: Qt.AlignLeft
                        verticalItemAlignment: Qt.AlignVCenter
                        spacing: 10

                        Icon {
                            visible: !bar.compact
                            source: "../icons/arch-symbolic.svg"
                            width: 16
                            height: 16
                            sourceSize: Qt.size(16, 16)
                            fillMode: Image.PreserveAspectFit
                        }

                        CpuPercentage   { visible: bar.compact }
                        Divider         { visible: bar.compact }
                        MemoryPercentage { visible: bar.compact }

                        Row {
                            visible: !bar.compact

                            Item {
                                id: maximizedMark

                                readonly property bool shown: bar.activeMaximized

                                // The icon and the gap after it
                                width: shown ? 20 : 0
                                height: 14
                                anchors.verticalCenter: parent.verticalCenter
                                Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 14
                                    height: 14
                                    source: "../icons/maximized.svg"
                                    sourceSize: Qt.size(14, 14)
                                    opacity: maximizedMark.shown ? 0.85 : 0
                                    scale: maximizedMark.shown ? 1 : 0.4
                                    Behavior on opacity { NumberAnimation { duration: 160 } }
                                    Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutBack } }
                                }
                            }

                            Text {
                                id: windowTitle
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, 400)
                                elide: Text.ElideRight
                                text: bar.shownTitle
                                font.pixelSize: 14
                                font.weight: Font.Medium
                                color: Theme.adapt("#bdbdbd")
                            }
                        }

                        Text {
                            id: windowAppId
                            visible: !bar.compact
                            elide: Text.ElideRight
                            text: bar.shownAppId
                            font.pixelSize: 11
                            color: Theme.adapt("#909090")
                        }
                    }
                }

                BarPill {
                    x: (parent.width - width) / 2
                    y: (parent.height - height) / 2

                    Grid {
                        rows: 1
                        columns: 0
                        horizontalItemAlignment: Qt.AlignLeft
                        verticalItemAlignment: Qt.AlignVCenter
                        spacing: 4

                        Repeater {
                            // Keeps the pills, so they fade between states
                            model: ScriptModel {
                                values: bar.workspaceModel
                            }

                            WorkspacePill {
                                wsIndex: modelData
                                focused: bar.monitor?.activeWorkspace?.id === modelData
                                occupied: {
                                    const ws = Hyprland.workspaces.values.find(w => w.id === modelData)
                                    return ws !== undefined && ws !== null
                                }
                            }
                        }
                    }
                }

                BarPill {
                    horizontalPadding: 7

                    x: parent.width - width
                    y: (parent.height - height) / 2

                    Row {
                        Grid {
                            anchors.verticalCenter: parent.verticalCenter
                            rows: 1
                            columns: 0
                            horizontalItemAlignment: Qt.AlignLeft
                            verticalItemAlignment: Qt.AlignVCenter
                            spacing: 10

                            // Only with a laptop battery
                            BatteryWidget {
                                id: batteryWidget
                                visible: !bar.compact && available
                            }

                            Divider {
                                visible: batteryWidget.visible && mediaWidget.visible
                            }

                            MediaWidget {
                                id: mediaWidget
                                visible: !bar.compact && hasMedia
                                screen: bar.screen
                            }

                            Divider {
                                visible: sysTray.visible && (batteryWidget.visible || mediaWidget.visible)
                            }

                            SysTrayWidget {
                                id: sysTray
                                visible: count > 0
                                screen: bar.screen
                            }

                            Divider { visible: sysTray.visible && utilityButtons.anyShown }

                            UtilityButtons { id: utilityButtons }

                            Icon {
                                visible: SettingsData.s.bar.showVpnProxy && VpnState.active
                                source: "../icons/vpn.svg"
                                width: 16
                                height: 16
                                sourceSize: Qt.size(16, 16)
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                                antialiasing: true
                            }

                            Divider { visible: KeyboardLayout.multiple }

                            KeyboardLayoutWidget {
                                visible: KeyboardLayout.multiple
                            }

                            Divider { visible: SettingsData.s.bar.showClockAndDate }

                            ClockWidget {
                                visible: SettingsData.s.bar.showClockAndDate
                            }

                            Divider {
                                visible: !bar.compact && (SettingsData.s.bar.showBluetooth || SettingsData.s.bar.showNetwork)
                            }

                            BluetoothWidget {
                                visible: !bar.compact && SettingsData.s.bar.showBluetooth
                            }

                            WifiWidget {
                                visible: !bar.compact && SettingsData.s.bar.showNetwork
                            }
                        }

                        Item {
                            anchors.verticalCenter: parent.verticalCenter
                            width: settingsButton.width
                            height: settingsButton.height

                            Row {
                                id: settingsButton

                                leftPadding: 10
                                spacing: 8

                                Divider {
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Icon {
                                    id: settingsIcon

                                    width: 16
                                    height: 16
                                    source: "../icons/settings.svg"
                                    sourceSize: Qt.size(32, 32)
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    mipmap: true
                                    opacity: settingsArea.containsMouse || bar.sidebarOpen ? 1 : 0.75
                                }
                            }

                            MouseArea {
                                id: settingsArea

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: bar.sidebarRequested()
                            }
                        }
                    }
                }
            }
        }
    }
}
