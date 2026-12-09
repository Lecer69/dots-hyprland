import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Notifications
import Quickshell.Wayland
import qs.settings.data
import qs.common
import qs.tools

PanelWindow {
    id: root
    color: "transparent"
    anchors.bottom: true
    anchors.right: true

    visible: notifModel.count > 0
    implicitWidth: notifModel.count > 0 ? 450 : 0
    implicitHeight: notifModel.count > 0 ? notifColumn.implicitHeight + 16 : 0

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusiveZone: notifModel.count > 0 ? 0 : -1
    // Only while typing a reply
    WlrLayershell.keyboardFocus: keyboard.mode

    property Item replyCard: null

    // The first landscape screen (portrait ones are side monitors), else the first
    readonly property var mainScreen: Quickshell.screens.find(s => s.width >= s.height) ?? Quickshell.screens[0]
    property var focusedScreen: null
    screen: SettingsData.s.general.notificationsMainMonitorOnly
        ? root.mainScreen
        : (focusedScreen ?? Quickshell.screens[0])

    NotificationServer {
        id: server
        keepOnReload: true
        actionsSupported: true
        inlineReplySupported: true

        onNotification: (notif) => {
            const app = notif.appName ?? ""
            NotificationState.noteApp(app)
            const mode = NotificationState.mode(app)
            if (mode === "off") return

            if (mode !== "popup") {
                const icon = notif.appIcon
                const iconSource = !icon || icon === "" ? ""
                    : (icon.startsWith("/") || icon.startsWith("file://")) ? icon
                    : "image://icon/" + icon

                NotificationHistory.add({
                    appName: app,
                    summary: notif.summary,
                    body: notif.body,
                    appIcon: iconSource,
                    // A provider's image goes with the notification; the app icon stands in
                    image: (notif.image ?? "").startsWith("image://") ? "" : (notif.image ?? ""),
                    timestamp: Date.now(),
                    transient: notif.transient
                })
            }

            if (mode === "center") return
            if (NotificationState.dnd && notif.urgency !== NotificationUrgency.Critical) return

            if (SettingsData.s.gaming.disableNotifications) {
                const focusedAppId = ToplevelManager.activeToplevel?.appId ?? ""
                if (GameApps.isGame(focusedAppId)) return
            }

            if (notifModel.count === 0) {
                const focusedName = Hyprland.focusedMonitor?.name
                for (let i = 0; i < Quickshell.screens.length; i++) {
                    if (Quickshell.screens[i].name === focusedName) {
                        root.focusedScreen = Quickshell.screens[i]
                        break
                    }
                }
            }

            if (notifModel.count >= 8) {
                // Its card removes itself once the notification closes
                const oldest = notifModel.get(0).notif
                if (oldest) oldest.expire()
                else notifModel.remove(0)
            }

            // Kept while its card shows; untracked ones are dropped as "dismissed"
            notif.tracked = true
            notifModel.append({ notif: notif })
        }
    }

    PanelKeyboard {
        id: keyboard

        open: root.replyCard !== null
        initialFocus: root.replyCard?.replyField ?? null
    }

    ListModel {
        id: notifModel
        onCountChanged: {
            if (count === 0) root.focusedScreen = null
        }
    }

    Column {
        id: notifColumn
        anchors {
            bottom: parent.bottom
            right: parent.right
            margins: 10
        }
        spacing: 4
        property int count: notifModel.count

        Repeater {
            model: notifModel
            delegate: NotificationCard {
                id: card

                notification: model.notif
                onDismissed: {
                    if (root.replyCard === card) root.replyCard = null
                    if (index < 0) return
                    if (notifModel.count > 1) {
                        notifModel.remove(index)
                    } else {
                        card.leaving = true
                        leaveTimer.restart()
                    }
                }
                onReplyingChanged: {
                    if (card.replying) root.replyCard = card
                    else if (root.replyCard === card) root.replyCard = null
                }

                Timer {
                    id: leaveTimer
                    interval: 180
                    onTriggered: {
                        if (index >= 0 && index < notifModel.count)
                            notifModel.remove(index)
                    }
                }
            }
        }
    }
}
