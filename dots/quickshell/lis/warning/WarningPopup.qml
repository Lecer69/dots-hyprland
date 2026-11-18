import QtQuick
import qs.hover

ScreenPopup {
    // Below the volume and brightness popups
    offset: 60
    showing: WarningState.visible
    icon: "../icons/warning.svg"
    label: WarningState.text
}
