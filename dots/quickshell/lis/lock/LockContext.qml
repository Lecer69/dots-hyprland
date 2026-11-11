pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import QtQuick

QtObject {
    id: root

    signal unlocked()
    signal unlockedWithPassword(string password)
    signal authFailed()
    // Someone is at the keyboard
    signal attention()

    property bool active: false
    // Shown as a hint: a phone can end this lock
    property bool phoneUnlock: false

    property bool authenticating: false
    property string password: ""
    property bool capsLockOn: false

    // Shared by every lock surface
    readonly property string userName: Quickshell.env("USER") || "user"

    property string _submitted: ""

    // For counting what arrived since
    property real lockedAt: 0

    // One hyprctl call per lock
    onActiveChanged: {
        if (!active) return
        lockedAt = Date.now()
        _devicesProc.running = true
    }

    property Process _devicesProc: Process {
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            id: devicesOut
            onStreamFinished: {
                try {
                    const kbs = JSON.parse(devicesOut.text).keyboards ?? []
                    const kb = kbs.find(k => k.main) ?? kbs[0]
                    if (!kb) return
                    root.capsLockOn = kb.capsLock === true
                } catch (e) {
                    console.warn("[lock] failed to read keyboard state:", e)
                }
            }
        }
    }

    property PamContext _pam: PamContext {
        config: "hyprlock"

        onPamMessage: {
            if (_pam.responseRequired && root._submitted.length > 0) {
                _pam.respond(root._submitted)
            }
        }

        onCompleted: (result) => {
            root.authenticating = false
            if (result === PamResult.Success) {
                root.unlockedWithPassword(root._submitted)
                root.unlocked()
            } else {
                root.authFailed()
            }
            root._submitted = ""
            root.password = ""
        }
    }

    property Timer _watchdog: Timer {
        interval: 10000
        repeat: false
        onTriggered: {
            if (root.authenticating) {
                root._pam.abort()
                root.authenticating = false
                root._submitted = ""
                root.password = ""
                root.authFailed()
            }
        }
    }

    function submit() {
        if (root.authenticating || root.password.length === 0) return
        root._submitted = root.password
        root.authenticating = true
        _watchdog.restart()
        _pam.start()
    }

    function appendChar(ch) {
        if (!root.authenticating)
            root.password += ch
    }

    function backspace() {
        if (!root.authenticating && root.password.length > 0)
            root.password = root.password.slice(0, -1)
    }

    function clearPassword() {
        root.password = ""
    }

    function selectAllClear() {
        if (!root.authenticating)
            root.password = ""
    }

    // Shared by every screen, blocked ones too
    function handleKey(event) {
        root.attention()
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.submit()
            event.accepted = true
        } else if (event.key === Qt.Key_Backspace) {
            root.backspace()
            event.accepted = true
        } else if (event.key === Qt.Key_Escape) {
            root.clearPassword()
            event.accepted = true
        } else if (event.key === Qt.Key_A && (event.modifiers & Qt.ControlModifier)) {
            root.selectAllClear()
            event.accepted = true
        } else if (event.key === Qt.Key_CapsLock) {
            root.capsLockOn = !root.capsLockOn
            event.accepted = false
        } else if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) {
            event.accepted = true
        } else if (event.text.length > 0 && !event.isAutoRepeat) {
            root.appendChar(event.text)
            event.accepted = true
        }
    }
}
