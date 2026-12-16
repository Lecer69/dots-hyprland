import QtQuick

Text {
    property date now: new Date()
    property real fontSize: 90

    text: Qt.formatTime(now, "hh:mm")
    color: "#ffffff"
    style: Text.Raised
    styleColor: "#99000000"
    font.pixelSize: fontSize
    font.weight: Font.Medium
    font.letterSpacing: -2
}
