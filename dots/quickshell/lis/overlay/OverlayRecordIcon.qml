import QtQuick
import qs.common

Icon {
    property real iconSize: 18

    width: iconSize
    height: iconSize
    source: "../icons/record.svg"
    sourceSize: Qt.size(64, 64)
    fillMode: Image.PreserveAspectFit
    tint: false
}
