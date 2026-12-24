pragma Singleton

import QtCore
import QtQuick
import Quickshell
import Quickshell.Io
import qs.settings.components
import qs.settings.pages
import qs.settings

Singleton {
    id: root

    readonly property string homeDir: StandardPaths.writableLocation(StandardPaths.HomeLocation).toString().replace("file://", "")
    readonly property var s: adapter

    // Default center for a screen without its own position
    function clockPosition(name: string): var {
        const positions = root.s.desktopClock.positions ?? ({})
        const pos = positions[name]
        return pos ? { x: pos.x ?? 12, y: pos.y ?? 18 } : { x: 12, y: 18 }
    }

    function setClockPosition(name: string, x: real, y: real): void {
        const positions = Object.assign({}, root.s.desktopClock.positions ?? ({}))
        positions[name] = {
            x: Math.max(0, Math.min(100, Math.round(x))),
            y: Math.max(0, Math.min(100, Math.round(y)))
        }
        root.s.desktopClock.positions = positions
    }

    function resetClockPosition(name: string): void {
        const positions = Object.assign({}, root.s.desktopClock.positions ?? ({}))
        delete positions[name]
        root.s.desktopClock.positions = positions
    }

    function clockEnabledOn(name: string): bool {
        return !(root.s.desktopClock.disabledMonitors ?? []).includes(name)
    }

    function setClockEnabledOn(name: string, enabled: bool): void {
        const disabled = Array.from(root.s.desktopClock.disabledMonitors ?? [])
        const index = disabled.indexOf(name)
        if (!enabled && index < 0)
            disabled.push(name)
        else if (enabled && index >= 0)
            disabled.splice(index, 1)
        root.s.desktopClock.disabledMonitors = disabled
    }

    property bool _ready: false

    FileView {
        id: fileView
        path: homeDir + "/.config/lis/settings.json"
        watchChanges: true

        onFileChanged: reload()

        onAdapterUpdated: {
            if (root._ready)
                writeAdapter()
        }

        onLoaded: {
            if (adapter.desktopClock.type !== "digital" && adapter.desktopClock.type !== "dots")
                adapter.desktopClock.type = "digital";
            root._ready = true;
            if (!adapter.music.downloadFormatMigrated) {
                if (adapter.music.downloadFormat === "mp3")
                    adapter.music.downloadFormat = "best";
                adapter.music.downloadFormatMigrated = true;
            }
            adapter.overlay.inactiveAfter = Math.max(1, Math.min(30, adapter.overlay.inactiveAfter));
        }

        // Only seed when there's no file; writing on other failures could lose the user's settings
        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound)
                return
            console.log("[SettingsData] seeding defaults")
            root._ready = true
            writeAdapter()
        }

        // Blocks until parsed, so things made at startup (the boot lock) see real values
        Component.onCompleted: waitForJob()

        JsonAdapter {
            id: adapter

            property JsonObject general: JsonObject {
                property bool notificationsEnabled: true
                property bool enableIdleInhibitedByDefault: false
                property int notificationTimeout: 5
                property bool notificationsMainMonitorOnly: true
                property string accentColor: '#822828'
                property string colorScheme: 'expressive'
                property bool lightMode: false
                // Writes notification text to ~/.local/state/lis
                property bool keepNotificationHistory: false
                // An image behind every panel; "" follows each screen's wallpaper
                property bool panelWallpaper: true
                property string panelWallpaperImage: ''
                property real panelWallpaperDim: 0.85
                property bool panelWallpaperBlur: true
                property int panelWallpaperBlurRadius: 64
                // Shows the desktop behind panels when panelWallpaper is off
                property bool panelTransparency: false
                // Percent of the desktop showing through the panels
                property int panelTransparencyPercent: 20
                property bool panelBlur: false
                // Keeps both sidebars loaded so they open instantly
                property bool cacheSidebars: true
                // Minutes added to the displayed clocks only
                property int clockOffset: 0
            }

            // Hyprland's decoration:blur; applied while the shell runs
            property JsonObject blur: JsonObject {
                property int size: 8
                property int passes: 1
                property real noise: 0.01
                property real contrast: 0.89
                property real brightness: 1.0
                property real vibrancy: 0.17
                property real vibrancyDarkness: 0.0
                property bool xray: false
                property bool special: false
                property bool newOptimizations: true
                property bool popups: false
                property real popupsIgnoreAlpha: 0.2
                property bool inputMethods: false
                property real inputMethodsIgnoreAlpha: 0.2
                property string variant: "kawase"
                // Variant-specific options, reused by the variants that support them
                property real acrylicAberration: 0.025
                property real acrylicBulb: 48.0
                property real acrylicClarity: 0.82
                property real acrylicRefraction: 24.0
                property string acrylicTint: '#14EEF5FF'
                property string auroraColor1: '#29F0A0FF'
                property string auroraColor2: '#7A4DFFFF'
                property real auroraIntensity: 0.35
                property real auroraSpeed: 1.0
                property real dropsSpeed: 3.0
                property string fluidJarColor: '#CC3399FF'
                property real fluidJarDistortion: 8.0
                property real fluidJarFillAmount: 0.5
                property real fluidJarMass: 1.4
                property real fluidJarPrecision: 2.0
                property real fluidJarSpeed: 3.7
                property real fluidJarTurbulence: 1.2
                property real glassRefraction: 20.0
                property real glassRoughness: 1.0
                property real glassSize: 40.0
                property real hazeIntensity: 0.35
                property real hazeIridescence: 0.7
                property real heatShimmerSpeed: 1.0
                property real rippleDuration: 0.45
                property real rippleRadius: 400.0
                property real rippleStrength: 30.0
                property real rippleWidth: 32.0
                property real waterDamping: 0.95
                property real waterDuration: 12.0
                property real waterRadius: 20.0
                property real waterSpeed: 0.76
                property real waterStrength: 32.0
                // Uses Hyprland window rules to blur and make every desktop app transparent
                property bool desktopApps: false
                // Percent of the desktop showing through desktop apps
                property int desktopAppTransparencyPercent: 8
            }

            // Defaults for shadow and wobble follow ~/.config/hypr/hyprland/general.lua
            property JsonObject shadow: JsonObject {
                property bool enabled: true
                property int range: 8
                property int renderPower: 4
                property int offsetX: 0
                property int offsetY: 0
                property string color: '#BF050505'
                property string colorInactive: '#BF050505'
                property real scale: 1.0
                property bool sharp: false
            }

            property JsonObject glow: JsonObject {
                property bool enabled: false
                property int range: 10
                property int renderPower: 3
                property string color: '#EE33CCFF'
                property string colorInactive: '#EE33CCFF'
            }

            property JsonObject motionBlur: JsonObject {
                property bool enabled: false
                property int samples: 7
            }

            property JsonObject wobble: JsonObject {
                property bool enabled: true
                property int mesh: 32
                property real stiffness: 400.0
                property real damping: 20.0
                property real mass: 0.75
                property real intensity: 0.2
                property real valueEpsilon: 0.25
                property real velocityEpsilon: 2.0
            }

            // Applied to Xcursor, GTK, Qt and Hyprland
            property JsonObject cursor: JsonObject {
                property string theme: "Bibata-Modern-Classic"
                property int size: 24
            }

            // On/off, the timeout and history are in general
            property JsonObject notifications: JsonObject {
                // ms since the epoch; Do Not Disturb until then
                property real dndUntil: 0
                property bool scheduleEnabled: false
                // Minutes past midnight
                property int scheduleFrom: 1320
                property int scheduleTo: 420
                // Turned off by hand during the schedule
                property real scheduleSkipUntil: 0
                // A notification when RAM usage goes above this percentage
                property bool memoryWarning: true
                property int memoryWarningPercent: 90
                // App name -> "popup", "center" or "off"; absent is "all"
                property var rules: ({})
                property var knownApps: []
                // App names whose notifications show no action or reply buttons
                property var noButtonsApps: []
            }

            // wl-gammactl-rust's values; they scale what Color Settings has set, and the temperature warms it further
            property JsonObject nightLight: JsonObject {
                property bool enabled: false
                property int temperature: 4000
                property real brightness: 1.0
                property real contrast: 0.9
                property real gamma: 1.0
                property real saturation: 0.8
                property bool reminder: true
                // Minutes past midnight
                property int reminderTime: 1260
            }

            property JsonObject overlay: JsonObject {
                property bool enabled: true
                // Only while a fullscreen app is on the selected monitor's workspace
                property bool fullscreenOnly: true
                // Empty follows the first landscape monitor
                property string monitor: ""
                // Position in percent of the monitor
                property int positionX: 50
                property int positionY: 98
                property bool showMic: true
                property bool showMicAlways: true
                property bool showNotifications: true
                property bool showRecording: true
                property bool vertical: false
                property bool flip: false
                property int lineWidth: 120
                property int scale: 100
                property real opacity: 0.9
                // Seconds without input before it fades (1-30)
                property int inactiveAfter: 10
                // Percent
                property int inactiveOpacity: 30
                property int inactiveScale: 90
            }

            property JsonObject bar: JsonObject {
                property string position: "top"
                // Hides the bar until the pointer reaches its edge
                property bool hoverToReveal: false
                property bool revealInFullscreen: false
                // Height of the edge strip that shows the bar
                property int hoverRegion: 4
                // The colors have a light mode copy
                property string pillColor: "#c30f0f0f"
                property string pillColorLight: "#c3f5f5f5"
                // 0 hides the border
                property int pillBorderWidth: 1
                property string pillBorderColor: "#26ffffff"
                property string pillBorderColorLight: "#26000000"
                property bool pillBlur: false
                property bool showBluetooth: true
                property bool showGameMode: false
                property bool showNetwork: true
                property bool showVpnProxy: false
                property bool showClockAndDate: true
                property bool showClockOnly: false
                property bool showColorPicker: false
                property bool showScreenshot: false
                property bool showNightLight: false
                property bool showMicrophone: true
                property bool showIdleInhibit: true
                property bool showNotification: true
                property int workspaceNumbers: 10
                // Screen name -> its own workspace count; others use workspaceNumbers
                property var workspaceNumbersPerMonitor: ({})
                // Screen name -> the workspace it opens on when Hyprland starts; others use their block's first
                property var startWorkspacePerMonitor: ({})
                property string workspaceStyle: "numbers"
                property bool onlyAccessibleWorkspaces: false
                property bool trayIconTint: true
                // Behind a ⋯ button until clicked
                property bool collapseTray: true
                property bool workspaceIconTint: true
            }

            property JsonObject desktopClock: JsonObject {
                property bool enabled: true
                // digital, dots
                property string type: "digital"
                property bool showDate: true
                property bool showSeconds: true
                // Percent of the base size
                property int scale: 100
                // Screen name -> clock center in percent of that screen
                property var positions: ({})
                // Screen names where the clock is hidden
                property var disabledMonitors: []
            }

            property JsonObject sidebar: JsonObject {
                // Right sidebar quick settings, in order
                property var quickButtons: ["mute", "deafen", "awake", "gamemode", "dnd", "nightlight", "wifi", "bluetooth", "colorpicker", "screenshot"]
                property int notificationsHeight: 280
            }

            property JsonObject clipboard: JsonObject {
                property bool autoDelete: false
                property int maxAgeDays: 7
            }

            property JsonObject tracking: JsonObject {
                property bool wellbeingEnabled: true
                property bool internetUsageEnabled: true
            }

            property JsonObject workspaceOverview: JsonObject {
                property int rows: 2
                property int columns: 5
                property real scale: 0.15
                property bool orderBottomUp: true
                property bool orderRightLeft: false
                property bool centerIcons: false
            }

            property JsonObject lockScreen: JsonObject {
                property bool enableBlur: false
                property int blurSize: 15
                property int blurPasses: 5
                property real brightness: 0.8
                property bool blockVerticalScreens: false
                property bool muteMicOnLock: true
                property bool muteSpeakerOnLock: true
                // Off when a display manager already handled the login
                property bool lockOnLogin: true
            }

            property JsonObject wallpaper: JsonObject {
                // small, medium, large
                property string deckSize: "medium"
                property int skewPercent: 25
                property int cornerRadius: 6
                property int visibleSlices: 6
                property int transitionMs: 260
                property bool slideshowEnabled: false
                property int slideshowMinutes: 15
                // Preset titles; empty takes every preset
                property var slideshowPresets: []
            }

            property JsonObject dock: JsonObject {
                property bool enabled: false
                property var pinnedApps: []
                property bool hoverToReveal: false
                property int hoverRegion: 6
                property int hideDelay: 400
                property bool allScreens: true
                property bool showOverviewButton: true
                property int iconSize: 28
            }

            // Minutes
            property JsonObject phone: JsonObject {
                property bool enabled: false
                property bool usb: false
                // Empty for ~/Pictures/Phone
                property string snapFolder: ""
                property bool snapClipboard: true
                // The relay server, for when the phone can't reach this PC on the network
                property string relayHost: ""
                property int relayPort: 47421
                property string relayPassword: ""
            }

            property JsonObject devices: JsonObject {
                // Only what was changed in Settings > Devices: "input.sensitivity" -> value
                property var overrides: ({})
            }

            property JsonObject hypridle: JsonObject {
                property int lockTimeout: 5
                property int screenOffTimeout: 10
                property int suspendTimeout: 15
            }

            property JsonObject calendar: JsonObject {
                // A notification at a timed note's time
                property bool reminders: true
                // Minutes
                property int remindBefore: 0
                // Today's notes, once a day after unlocking
                property bool morningSummary: true
                // Minutes past midnight
                property int summaryTime: 480
            }

            // This machine's battery, when it has one
            property JsonObject battery: JsonObject {
                // At 15% and 5%
                property bool lowWarning: true
                property bool suspendOnLow: false
                // Percent
                property int suspendLevel: 3
            }

            property JsonObject gaming: JsonObject {
                // Window app ids that count as a game
                property var appIds: ["osu!", "osu.exe", "neki.exe"]
                property bool disableNotifications: true
                property bool backdropOtherMonitors: false
                property real backdropOpacity: 0.6
                property string backdropColor: "#000000"
                // ms
                property int backdropFadeDuration: 400
                // Switches to Performance when gamemoderun starts and restores the profile afterwards
                property bool autoPowerProfile: true
                // Warns when gamemoderun starts on a power profile that isn't performance
                property bool warnPowerProfile: true
                // Starts Vice when gamemoderun starts a game
                property bool startVice: true
            }

            // scripts/lis-music.py
            property JsonObject music: JsonObject {
                // Empty follows the last folder a download went to
                property string downloadDir: ''
                property string downloadFormat: 'best'
                property bool downloadFormatMigrated: false
                // Optional proxy for Spotify lookup, artwork and yt-dlp
                property string proxyUrl: ''
                // Login buttons opt in to cookies from the XDG default browser
                property bool youtubeLoginEnabled: false
                property bool spotifyLoginEnabled: false
            }

            // ~/.config/hypr/hyprland/scripts/cleanup.sh
            property JsonObject cleanup: JsonObject {
                // Package versions the pacman cache keeps
                property int pacmanKeep: 2
                // cleanup.sh item names
                property var selected: ["pacman", "coredumps", "yay", "thumbnails", "crashes"]
            }

            // scripts/dots-update.sh
            property JsonObject dotsUpdater: JsonObject {
                // Zip hypr and quickshell into ~/.dots-hyprland-backups first
                property bool backup: true
                // Replace ~/.config/quickshell and restart the shell
                property bool updateShell: true
                // Check on login and unlock and notify through notify-send
                property bool reminder: false
            }
        }
    }
}
