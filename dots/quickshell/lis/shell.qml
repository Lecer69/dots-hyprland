pragma ComponentBehavior: Bound
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick
import qs.bar
import qs.overlay
import qs.dock
import qs.notification
import qs.volume
import qs.brightness
import qs.hover
import qs.overview
import qs.tools
import qs.common
import qs.lock
import qs.polkit
import qs.settings
import qs.settings.data
import qs.gamma
import qs.todo
import qs.calendar
import qs.reminder
import qs.cheatsheet
import qs.activity
import qs.battery
import qs.workspaces
import qs.network
import qs.bluetooth
import qs.audio
import qs.taskmanager
import qs.displays
import qs.wallpaper
import qs.osu
import qs.hypridle
import qs.desktop
import qs.notes
import qs.goals
import qs.screenshot
import qs.clip
import qs.leftsidebar
import qs.phone
import qs.proton
import qs.music
import qs.hyprcustom
import qs.warning

ShellRoot {
    id: root

    WallpaperLayer {
    }

    // Kept across hot reloads, which would otherwise lock the screen again
    PersistentProperties {
        id: bootLock
        reloadableId: "bootLock"

        property bool done: false
        // Latched at the first secure lock, so unlocking doesn't hide the bar again
        property bool covered: false

        onLoaded: {
            if (!done && Quickshell.env("ON_HYPRSTART") === "true") {
                done = true
                if (SettingsData.s.lockScreen.lockOnLogin) {
                    screenLock.lockAtBoot()
                } else {
                    // A display manager already asked for the password
                    covered = true
                }
                WorkspaceBlocks.focusStartWorkspaces()
            } else if (done) {
                // A reload after the first load: the boot lock already ran
                covered = true
            }
        }
    }

    property ScreenLock screenLock: ScreenLock {
    }

    // Starts at boot, so the cursor settings are written and watched even before Settings opens
    readonly property var cursorService: CursorService

    // Nothing shows until the boot lock actually covers the screens, so no frame of bar before it
    readonly property bool bootLocking: Quickshell.env("ON_HYPRSTART") === "true"
        && SettingsData.s.lockScreen.lockOnLogin && !bootLock.covered

    property Connections _bootCoverWatcher: Connections {
        target: screenLock

        function onSecureChanged() {
            if (screenLock.secure)
                bootLock.covered = true
        }
    }

    property Timer _bootLockFallback: Timer {
        interval: 3000
        running: root.bootLocking
        onTriggered: bootLock.covered = true
    }

    // Keeps each screen's panel wallpaper decoded, so a panel shows it from its first frame
    Variants {
        model: PanelWallpaper.enabled ? Quickshell.screens : []

        delegate: Image {
            required property ShellScreen modelData

            visible: false
            source: PanelWallpaper.url(PanelWallpaper.image !== "" ? PanelWallpaper.image : screenLock.wallpaperFor(modelData.name))
            sourceSize: PanelWallpaper.sizeFor(modelData)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
    }

    HypridleService {
        enabled: !IdleInhibitState.idleInhibited
    }

    NightLightReminder {
    }

    DotsUpdateReminder {
        locked: screenLock.isLocked || root.bootLocking
    }

    BatteryAlerts {
    }

    MemoryWarning {
    }

    GameModeWarning {
    }

    CalendarReminders {
        locked: screenLock.isLocked
    }

    WorkspaceOverviewLayer {
        id: workspaceOverviewLayer
    }

    DesktopClock {
    }

    ActivityWindow {
        id: activityWindow
        locked: screenLock.isLocked
    }

    BatteryWindow {
        id: batteryWindow
    }

    CheatsheetWindow {
        id: cheatsheetWindow
    }

    SettingsWindow {
        id: settingsWindow
    }

    NotificationCenterWindow {
        id: notificationCenterWindow
    }

    GammaWindow {
        id: gammaWindow
    }

    NetworkWindow {
        id: networkWindow
    }

    BluetoothWindow {
        id: bluetoothWindow
    }

    AudioWindow {
        id: audioWindow
    }

    TaskManagerWindow {
        id: taskManagerWindow
    }

    ProtonWindow {
        id: protonWindow
    }

    HyprCustomWindow {
        id: hyprCustomWindow
    }

    DisplaysWindow {
        id: displaysWindow
    }

    WallpaperWindow {
        id: wallpaperWindow
    }

    WallpaperSlideshow {
    }

    PhoneWindow {
        id: phoneWindow
        onSettingsRequested: settingsWindow.shown = true
        onChatRequested: phoneChatWindow.shown = true
    }

    PhoneChatWindow {
        id: phoneChatWindow
        onSettingsRequested: settingsWindow.shown = true
    }

    TodoWindow {
        id: todoWindow
    }

    MusicWindow {
        id: musicWindow
    }

    NotesWindow {
        id: notesWindow
    }

    GoalsWindow {
        id: goalsWindow
    }

    ScreenFreeze {
    }

    CalendarWindow {
        id: calendarWindow
    }

    ReminderWindow {
        id: reminderWindow
    }

    ClipWindow {
        id: clipWindow
    }

    PowerDialog {
        id: powerDialog
    }

    SidebarMenu {
        id: sidebarMenu
    }

    LeftSidebarWindow {
        id: leftSidebar
        onTodoRequested: todoWindow.shown = true
    }

    HyprDecorations {
    }

    Dock {
        active: !root.bootLocking
        locked: screenLock.isLocked
    }

    Process {
        command: ["snixembed", "--fork"]
        running: true
    }

    OverlayWindow {
        hidden: screenLock.isLocked || root.bootLocking
    }

    NotificationPopup {
        visible: !screenLock.isLocked && !root.bootLocking && notificationCount > 0 && !fullscreen
    }

    OsuBackdrop {
    }

    Overview {
    }

    Variants {
        model: Quickshell.screens
        delegate: QtObject {
            id: screenCtx

            required property var modelData


            property var hyprMonitor: Hyprland.monitorFor(modelData)
            property int wsId: hyprMonitor?.activeWorkspace?.id ?? -1
            property bool fullscreen: HyprlandData.hasFullscreen(wsId)
            property bool show: !screenLock.isLocked && !root.bootLocking && !fullscreen

            property var bar: Bar {
                screen: modelData
                // Stays mapped while locked: Hyprland puts a newly mapped top layer above a fullscreen window
                visible: BarState.barShown && !root.bootLocking
                sidebarOpen: sidebarMenu.isOpen && sidebarMenu.screen === modelData
                onSidebarRequested: sidebarMenu.toggle(modelData)
            }
            property var volBar: Loader {
                active: screenCtx.show
                sourceComponent: Component {
                    VolumeHoverBar {
                        screen: modelData
                        onClicked: sidebarMenu.toggle(modelData)
                    }
                }
            }
            property var volPop: Loader {
                active: screenCtx.show
                sourceComponent: Component {
                    VolumePopup {
                        screen: modelData
                    }
                }
            }
            property var briBar: Loader {
                active: screenCtx.show
                sourceComponent: Component {
                    BrightnessHoverBar {
                        screen: modelData
                        onClicked: leftSidebar.toggle(modelData)
                    }
                }
            }
            property var warnPop: Loader {
                active: !screenLock.isLocked && WarningState.visible && WarningState.screenName === modelData.name
                sourceComponent: Component {
                    WarningPopup {
                        screen: modelData
                    }
                }
            }
            property var briPop: Loader {
                active: screenCtx.show
                sourceComponent: Component {
                    BrightnessPopup {
                        screen: modelData
                    }
                }
            }
        }
    }

    PolkitPopup {
        visible: !screenLock.isLocked && !root.bootLocking
    }
}
