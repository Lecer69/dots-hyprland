import QtQuick
import qs.common

Item {
    id: root

    // The preview shows every enabled element with sample values
    property bool preview: false
    property bool micMuted: false
    property int unread: 0
    property bool showMic: true
    property bool showMicAlways: true
    property bool showNotifications: true
    property bool recording: false
    property bool showRecording: true
    property bool vertical: false
    property bool flip: false
    property int lineWidth: 120
    property real uiScale: 100
    property real contentOpacity: 0.9

    readonly property real s: Math.max(0.05, root.uiScale / 100)
    readonly property real micSize: Math.max(8, Math.round(20 * root.s))
    readonly property real notifSize: Math.max(8, Math.round(18 * root.s))
    readonly property real recordSize: Math.max(8, Math.round(18 * root.s))
    readonly property real countSize: Math.max(9, Math.round(13 * root.s))
    readonly property real lineThickness: Math.max(2, Math.round(4 * root.s))
    readonly property real gap: Math.max(2, Math.round(6 * root.s))
    readonly property real iconSpacing: Math.max(4, Math.round(10 * root.s))
    readonly property bool micVisible: root.showMic && (root.preview || root.showMicAlways || root.micMuted)
    readonly property bool notifVisible: root.showNotifications && (root.preview || root.unread > 0)
    readonly property bool recordVisible: root.showRecording && (root.preview || root.recording)
    readonly property bool hasIcons: root.micVisible || root.notifVisible || root.recordVisible
    readonly property int iconCount: (root.micVisible ? 1 : 0) + (root.notifVisible ? 1 : 0) + (root.recordVisible ? 1 : 0)
    // Fewer statuses take less of the line: 35%, 65%, then full
    readonly property real lineFactor: root.iconCount === 0 ? 0.35 : root.iconCount === 1 ? 0.65 : 1
    readonly property real lineLength: Math.max(12, Math.round(root.lineWidth * root.s * root.lineFactor))
    readonly property real lineCenterX: root.vertical
        ? (root.flip ? root.lineThickness / 2 : vbox.implicitWidth - root.lineThickness / 2)
        : hbox.implicitWidth / 2
    readonly property real lineCenterY: root.vertical
        ? vbox.implicitHeight / 2
        : (root.flip ? root.lineThickness / 2 : hbox.implicitHeight - root.lineThickness / 2)

    implicitWidth: root.vertical ? vbox.implicitWidth : hbox.implicitWidth
    implicitHeight: root.vertical ? vbox.implicitHeight : hbox.implicitHeight
    width: implicitWidth
    height: implicitHeight
    opacity: root.contentOpacity
    Behavior on opacity {
        NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
    }

    Item {
        id: hbox

        visible: !root.vertical
        width: implicitWidth
        height: implicitHeight
        implicitWidth: Math.max(root.lineLength, iconsRow.visible ? iconsRow.implicitWidth : 0)
        implicitHeight: (iconsRow.visible ? iconsRow.implicitHeight + root.gap : 0) + root.lineThickness

        Row {
            id: iconsRow

            x: Math.round((hbox.width - implicitWidth) / 2)
            y: root.flip ? root.lineThickness + root.gap : 0
            width: implicitWidth
            height: implicitHeight
            visible: root.hasIcons
            spacing: root.iconSpacing

            OverlayMicIcon {
                visible: root.micVisible
                iconSize: root.micSize
                muted: root.micMuted
            }
            OverlayNotificationIcon {
                visible: root.notifVisible
                iconSize: root.notifSize
                textSize: root.countSize
                badgeSpacing: Math.max(2, Math.round(4 * root.s))
                countText: root.preview ? "1" : (root.unread > 99 ? "99+" : String(root.unread))
            }
            OverlayRecordIcon {
                visible: root.recordVisible
                iconSize: root.recordSize
            }
        }

        Rectangle {
            x: Math.round((hbox.width - width) / 2)
            y: root.flip ? 0 : (iconsRow.visible ? iconsRow.implicitHeight + root.gap : 0)
            width: root.lineLength
            height: root.lineThickness
            radius: root.lineThickness / 2
            color: "#ffffff"
        }
    }

    Item {
        id: vbox

        visible: root.vertical
        width: implicitWidth
        height: implicitHeight
        implicitWidth: (iconsColumn.visible ? iconsColumn.implicitWidth + root.gap : 0) + root.lineThickness
        implicitHeight: Math.max(root.lineLength, iconsColumn.visible ? iconsColumn.implicitHeight : 0)

        Column {
            id: iconsColumn

            x: root.flip ? root.lineThickness + root.gap : 0
            y: Math.round((vbox.height - implicitHeight) / 2)
            width: implicitWidth
            height: implicitHeight
            visible: root.hasIcons
            spacing: root.iconSpacing

            OverlayMicIcon {
                visible: root.micVisible
                iconSize: root.micSize
                muted: root.micMuted
            }
            OverlayNotificationIcon {
                visible: root.notifVisible
                iconSize: root.notifSize
                textSize: root.countSize
                badgeSpacing: Math.max(2, Math.round(4 * root.s))
                countText: root.preview ? "1" : (root.unread > 99 ? "99+" : String(root.unread))
            }
            OverlayRecordIcon {
                visible: root.recordVisible
                iconSize: root.recordSize
            }
        }

        Rectangle {
            x: root.flip ? 0 : (iconsColumn.visible ? iconsColumn.implicitWidth + root.gap : 0)
            y: Math.round((vbox.height - height) / 2)
            width: root.lineThickness
            height: root.lineLength
            radius: root.lineThickness / 2
            color: "#ffffff"
        }
    }
}
