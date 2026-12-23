pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pipewire
import QtQuick
import qs.tools
import qs.settings.data
import qs.phone
import qs.wallpaper

QtObject {
    id: root

    property bool isLocked: false
    readonly property bool secure: _wlLock.secure
    signal lockedChanged()

    onIsLockedChanged: PhoneService.reportLock(root.isLocked)

    // Every lock comes through the same shortcut. Having been away means it's the idle timer, which
    // shouldn't wake the phone in the night.
    property IdleMonitor _idle: IdleMonitor {
        timeout: 10
        respectInhibitors: false
    }

    property real _askedPhoneAt: 0

    // Not once per key. At boot the daemon may not be there yet, which shouldn't use up the wait.
    function _askPhone() {
        const now = Date.now()
        if (!PhoneService.running || now - root._askedPhoneAt < 5000) return
        root._askedPhoneAt = now
        PhoneService.askToUnlock()
    }

    // PhoneService only says so after the daemon checked the phone's signature
    property Connections _phoneWatcher: Connections {
        target: PhoneService
        function onUnlockGranted(by) {
            if (!root.isLocked) return
            console.log("[lock] unlocked by", by)
            lockCtx.clearPassword()
            root._unlock()
        }
    }

    // Pre-blurred wallpaper cache, for an instant lock
    property WallpaperBlurCache _blurCache: WallpaperBlurCache {}

    function wallpaperFor(monitorName) {
        return WallpaperService.wallpaperFor(monitorName);
    }

    Component.onCompleted: root._warmDebounce.restart()

    // Primes and validates the blur for every locked screen
    function _warmBlurCache() {
        const ls = SettingsData.s.lockScreen
        if (!ls.enableBlur) return
        const seen = {}
        const screens = Quickshell.screens
        for (let i = 0; i < screens.length; i++) {
            const s = screens[i]
            if (ls.blockVerticalScreens && s.height > s.width) continue
            const wp = root.wallpaperFor(s.name)
            if (!wp || seen[wp]) continue
            seen[wp] = true
            root._blurCache.prime(wp, ls.blurSize, ls.blurPasses)
            root._blurCache.ensureCached(wp, ls.blurSize, ls.blurPasses)
        }
    }

    // After settings or screens settle
    property Timer _warmDebounce: Timer {
        interval: 1500
        onTriggered: root._warmBlurCache()
    }

    property Connections _lockSettingsWatcher: Connections {
        target: SettingsData.s.lockScreen
        function onEnableBlurChanged() { root._warmDebounce.restart() }
        function onBlurSizeChanged() { root._warmDebounce.restart() }
        function onBlurPassesChanged() { root._warmDebounce.restart() }
        function onBlockVerticalScreensChanged() { root._warmDebounce.restart() }
    }

    property Connections _screensWatcher: Connections {
        target: Quickshell
        function onScreensChanged() { root._warmDebounce.restart() }
    }

    property Connections _wallpaperWatcher: Connections {
        target: WallpaperService
        function onWallpapersChanged() {
            if (!WallpaperService.browsing) root._warmDebounce.restart()
        }
        function onBrowsingChanged() {
            if (!WallpaperService.browsing) root._warmDebounce.restart()
        }
    }

    function _focusFirstHorizontalMonitor() {
        var screens = Quickshell.screens
        for (var j = 0; j < screens.length; j++) {
            var s = screens[j]
            if (s.width >= s.height) {
                HyprlandData.dispatchFocusMonitor(s.name)
                break
            }
        }
    }

    // Only unmuted on unlock if the lock muted them
    property bool _micMutedByLock: false
    property bool _speakerMutedByLock: false

    property PwObjectTracker _audioTracker: PwObjectTracker {
        objects: [Pipewire.defaultAudioSource, Pipewire.defaultAudioSink]
    }

    // Re-mute whenever one comes back unmuted while locked (Pipewire can undo it at startup)
    property bool _micReady: Pipewire.defaultAudioSource?.ready ?? false
    on_MicReadyChanged: root._muteAudio()
    property bool _speakerReady: Pipewire.defaultAudioSink?.ready ?? false
    on_SpeakerReadyChanged: root._muteAudio()

    property Connections _micWatcher: Connections {
        target: Pipewire.defaultAudioSource?.audio ?? null
        function onMutedChanged() {
            root._muteAudio()
        }
    }

    property Connections _speakerWatcher: Connections {
        target: Pipewire.defaultAudioSink?.audio ?? null
        function onMutedChanged() {
            root._muteAudio()
        }
    }

    function _muteAudio() {
        if (!root.isLocked) return

        const mic = Pipewire.defaultAudioSource?.audio
        if (SettingsData.s.lockScreen.muteMicOnLock && root._micReady && mic && !mic.muted) {
            mic.muted = true
            root._micMutedByLock = true
        }

        const speaker = Pipewire.defaultAudioSink?.audio
        if (SettingsData.s.lockScreen.muteSpeakerOnLock && root._speakerReady && speaker && !speaker.muted) {
            speaker.muted = true
            root._speakerMutedByLock = true
        }
    }

    function _restoreAudio() {
        if (root._micMutedByLock) {
            root._micMutedByLock = false
            const mic = Pipewire.defaultAudioSource?.audio
            if (mic) mic.muted = false
        }
        if (root._speakerMutedByLock) {
            root._speakerMutedByLock = false
            const speaker = Pipewire.defaultAudioSink?.audio
            if (speaker) speaker.muted = false
        }
    }

    function lockAtBoot() {
        if (!SettingsData.s.lockScreen.lockOnLogin) return
        root.lock()
    }

    function lock() {
        if (root.isLocked || _wlLock.locked) return
        root.isLocked = true
        root._muteAudio()
        if (!root._idle.isIdle) root._askPhone()

        _wlLock.locked = true
        Qt.callLater(root._focusFirstHorizontalMonitor)

        root.lockedChanged()
    }

    function refocusLock() {
        if (!root.isLocked) return
        Qt.callLater(root._focusFirstHorizontalMonitor)
    }

    function _unlock() {
        _wlLock.locked = false
        root.isLocked = false
        root._restoreAudio()

        Qt.callLater(root._focusFirstHorizontalMonitor)

        root.lockedChanged()
    }

    property LockContext _ctx: LockContext {
        id: lockCtx
        active: root.isLocked
        phoneUnlock: root.isLocked && PhoneService.canUnlock
        onUnlocked: root._unlock()
        onAttention: root._askPhone()
        // Only the password opens the keyring; a phone unlock leaves it as it is
        onUnlockedWithPassword: (pw) => {
            if (root._keyringUnlock.running) return
            root._keyringUnlock.password = pw
            root._keyringUnlock.running = true
        }
    }

    // Through stdin: a command line is readable by any local user
    property Process _keyringUnlock: Process {
        property string password: ""

        command: ["gnome-keyring-daemon", "--replace", "--unlock", "--components=secrets"]
        stdinEnabled: true

        onStarted: {
            write(password)
            password = ""
            stdinEnabled = false // EOF: the daemon reads up to it
        }
        onExited: stdinEnabled = true
    }

    property WlSessionLock _wlLock: WlSessionLock {
        id: _wlLock
        locked: false

        // Every screen shows a lock surface
        onLockedChanged: {
            if (!locked && root.isLocked) {
                // The compositor ended the lock (another client, or a race); keep isLocked in sync
                root.isLocked = false
                root._restoreAudio()
                root.lockedChanged()
            }
        }

        WlSessionLockSurface {
            id: lockSurfaceRoot
            color: "#000000"

            readonly property bool isVertical: screen ? screen.height > screen.width : false
            readonly property bool blockThisScreen: SettingsData.s.lockScreen.blockVerticalScreens && isVertical

            Rectangle {
                id: blockedCover
                anchors.fill: parent
                visible: lockSurfaceRoot.blockThisScreen
                color: "black"

                // Typing works if this screen has focus
                focus: visible
                Keys.onPressed: (event) => lockCtx.handleKey(event)

                MouseArea {
                    anchors.fill: parent
                    onClicked: blockedCover.forceActiveFocus()
                }
            }

            // Blocked screens get no lock surface
            Loader {
                anchors.fill: parent
                active: !lockSurfaceRoot.blockThisScreen
                focus: active

                sourceComponent: LockSurface {
                    context: lockCtx
                    enableBlur: SettingsData.s.lockScreen.enableBlur
                    blurSize: SettingsData.s.lockScreen.blurSize
                    blurPasses: SettingsData.s.lockScreen.blurPasses
                    brightness: SettingsData.s.lockScreen.brightness
                    blurCache: root._blurCache
                    wallpaperPath: root.wallpaperFor(lockSurfaceRoot.screen ? lockSurfaceRoot.screen.name : "")
                }
            }
        }
    }

    property GlobalShortcut _shortcutLock: GlobalShortcut {
        name: "lock"
        description: "Lock the screen"
        onPressed: root.lock()
    }

    property GlobalShortcut _shortcutFocus: GlobalShortcut {
        name: "lockFocus"
        description: "Re-focus lock input after suspend/resume"
        onPressed: root.refocusLock()
    }
}