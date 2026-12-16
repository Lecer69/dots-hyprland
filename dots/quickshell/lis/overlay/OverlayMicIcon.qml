import QtQuick
import qs.common

Icon {
    property real iconSize: 20
    property bool muted: true

    width: iconSize
    height: iconSize
    source: muted ? "../icons/mic-off.svg" : "../icons/mic-on.svg"
    sourceSize: Qt.size(64, 64)
    fillMode: Image.PreserveAspectFit
    tint: false
}
