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
    // Blur comes from the same Hyprland rule as the shell's other popups
    WlrLayershell.namespace: "quickshell:popup"

    // Newest last; one card per app
    property var groups: []
    property bool fullscreen: Hyprland.monitorFor(screen)?.activeWorkspace?.hasFullscreen ?? false

    readonly property int notificationCount: {
        let count = 0
        for (const group of root.groups)
            count += group.notifications.length
        return count
    }

    visible: root.notificationCount > 0 && !fullscreen
    implicitWidth: root.notificationCount > 0 ? 450 : 0
    implicitHeight: root.notificationCount > 0 ? groupColumn.implicitHeight + 16 : 0

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusiveZone: root.notificationCount > 0 ? 0 : -1
    // Only while typing a reply
    WlrLayershell.keyboardFocus: keyboard.mode

    onNotificationCountChanged: if (root.notificationCount === 0) root.focusedScreen = null

    property Item replyCard: null

    // One timer per notification, independent of the group card's rows
    property var timeouts: []
    property var watchers: []
    property var pausedGroups: []
    property var replyingNotification: null

    // The first landscape screen (portrait ones are side monitors), else the first
    readonly property var mainScreen: Quickshell.screens.find(s => s.width >= s.height) ?? Quickshell.screens[0]
    property var focusedScreen: null
    screen: SettingsData.s.general.notificationsMainMonitorOnly
        ? root.mainScreen
        : (focusedScreen ?? Quickshell.screens[0])

    Component {
        id: timeoutComponent

        Timer {
            repeat: false
        }
    }

    Component {
        id: closeWatcherComponent

        Connections {
            property var notification
            target: notification
            function onClosed() { root.removeNotification(notification) }
        }
    }

    function watchNotification(notification): void {
        const watcher = closeWatcherComponent.createObject(root, { notification: notification })
        if (watcher)
            root.watchers = root.watchers.concat([{ notification: notification, watcher: watcher }])
    }

    function unwatchNotification(notification): void {
        const index = root.watchers.findIndex(entry => entry.notification === notification)
        if (index < 0) return
        const entry = root.watchers[index]
        entry.watcher.destroy()
        const next = root.watchers.slice()
        next.splice(index, 1)
        root.watchers = next
    }

    function _hasNotification(notification): bool {
        for (let i = 0; i < root.groups.length; i++) {
            if (root.groups[i].notifications.includes(notification))
                return true
        }
        return false
    }

    function startTimeout(notification): void {
        if (!notification || !root._hasNotification(notification)) return
        root.stopTimeout(notification)

        const timer = timeoutComponent.createObject(root)
        if (!timer) return
        timer.interval = notification.expireTimeout > 0 ? notification.expireTimeout : SettingsData.s.general.notificationTimeout * 1000
        timer.triggered.connect(() => notification.expire())
        root.timeouts = root.timeouts.concat([{ notification: notification, timer: timer }])

        const app = notification.appName ?? ""
        if (!root.pausedGroups.includes(app) && notification !== root.replyingNotification)
            timer.start()
    }

    function stopTimeout(notification): void {
        const index = root.timeouts.findIndex(entry => entry.notification === notification)
        if (index < 0) return
        const entry = root.timeouts[index]
        entry.timer.stop()
        entry.timer.destroy()
        const next = root.timeouts.slice()
        next.splice(index, 1)
        root.timeouts = next
    }

    function setGroupPaused(group, paused): void {
        const app = group?.appName ?? ""
        if (root.pausedGroups.includes(app) === paused) return

        root.pausedGroups = paused ? root.pausedGroups.concat([app])
            : root.pausedGroups.filter(name => name !== app)
        for (const entry of root.timeouts) {
            if ((entry.notification.appName ?? "") !== app) continue
            if (entry.notification === root.replyingNotification) continue
            if (paused) entry.timer.stop()
            else entry.timer.start()
        }
    }

    function setReplying(notification): void {
        if (root.replyingNotification === notification) return
        const previous = root.replyingNotification
        root.replyingNotification = notification
        if (previous) root.startTimeout(previous)
        if (notification) root.stopTimeout(notification)
    }

    function _oldestNotification(): var {
        for (let i = 0; i < root.groups.length; i++) {
            const group = root.groups[i]
            if (!group.leaving && group.notifications.length > 0)
                return group.notifications[group.notifications.length - 1]
        }
        return null
    }

    function addNotification(notification): void {
        if (root.notificationCount >= 8) {
            const oldest = root._oldestNotification()
            if (oldest) oldest.expire()
        }

        const app = notification.appName ?? ""
        const next = root.groups.slice()
        let index = -1
        for (let i = 0; i < next.length; i++) {
            if (next[i].appName === app) {
                index = i
                break
            }
        }

        if (index < 0) {
            next.push({ appName: app, notifications: [notification], expanded: false, leaving: false })
        } else {
            const group = next[index]
            next[index] = Object.assign({}, group, {
                notifications: group.leaving ? [notification] : [notification].concat(group.notifications),
                leaving: false
            })
        }

        notification.tracked = true
        root.groups = next
        root.watchNotification(notification)
        root.startTimeout(notification)
    }

    function removeNotification(notification): void {
        root.stopTimeout(notification)
        root.unwatchNotification(notification)
        if (root.replyingNotification === notification)
            root.replyingNotification = null

        let changed = false
        const next = root.groups.map(group => {
            if (group.leaving || !group.notifications.includes(notification))
                return group
            const notifications = group.notifications.filter(n => n !== notification)
            changed = true
            return Object.assign({}, group, notifications.length === 0
                ? { leaving: true }
                : { notifications: notifications })
        })
        if (changed)
            root.groups = next
    }

    function removeGroup(group): void {
        root.groups = root.groups.filter(g => g !== group)
    }

    function toggleGroup(group): void {
        const index = root.groups.indexOf(group)
        if (index < 0) return
        const next = root.groups.slice()
        next[index] = Object.assign({}, group, { expanded: !group.expanded })
        root.groups = next
    }

    function dismissGroup(group): void {
        for (const notification of group.notifications.slice())
            notification.dismiss()
    }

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

            if (root.notificationCount === 0) {
                const focusedName = Hyprland.focusedMonitor?.name
                for (let i = 0; i < Quickshell.screens.length; i++) {
                    if (Quickshell.screens[i].name === focusedName) {
                        root.focusedScreen = Quickshell.screens[i]
                        break
                    }
                }
            }

            root.addNotification(notif)
        }
    }

    PanelKeyboard {
        id: keyboard

        open: root.replyCard !== null
        initialFocus: root.replyCard?.replyField ?? null
    }

    Column {
        id: groupColumn
        anchors {
            bottom: parent.bottom
            right: parent.right
            margins: 10
        }
        spacing: 6

        Repeater {
            model: root.groups.length
            delegate: NotificationGroup {
                id: groupCard

                required property int index

                group: root.groups[index] ?? null

                onGroupDismissed: root.dismissGroup(groupCard.group)
                onToggled: root.toggleGroup(groupCard.group)
                onPausedChanged: root.setGroupPaused(groupCard.group, groupCard.paused)
                onGone: {
                    root.setGroupPaused(groupCard.group, false)
                    if (root.replyCard === groupCard) {
                        root.replyCard = null
                        root.setReplying(null)
                    }
                    root.removeGroup(groupCard.group)
                }
                onReplyRowChanged: {
                    root.setReplying(groupCard.replyRow?.notification ?? null)
                    if (groupCard.replyRow !== null)
                        root.replyCard = groupCard
                    else if (root.replyCard === groupCard)
                        root.replyCard = null
                }
            }
        }
    }
}
