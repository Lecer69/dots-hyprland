pragma Singleton
import QtQuick
import Quickshell.Io
import Quickshell.Hyprland

QtObject {
    id: root

    property bool visible: false
    // Followed while it shows, so a level read after showing still updates it
    property var device: null
    property real _value: 0
    readonly property real brightness: root.device ? root.device.brightness : root._value

    property var _timer: Timer {
        interval: 1800
        onTriggered: root.visible = false
    }

    property var _ipc: IpcHandler {
        target: "brightness"

        // After something else changed it
        function update(): void {
            root._step(0)
        }

        function increment(): void {
            root._step(0.05)
        }

        function decrement(): void {
            root._step(-0.05)
        }
    }

    // The focused screen's, ddcutil or backlight alike
    function _step(delta: real): void {
        const device = BrightnessService.device(Hyprland.focusedMonitor?.name ?? "")
        if (!device?.ready) return
        if (delta === 0) device.refresh()
        else device.setBrightness(device.brightness + delta)
        root.device = device
        root.visible = true
        root._timer.restart()
    }

    function show(val) {
        root.device = null
        root._value = val
        root.visible = true
        root._timer.restart()
    }
}
