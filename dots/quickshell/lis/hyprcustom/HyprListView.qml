import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.common

// One file's entries; each row has focusFirst(), and what the panel can't edit is counted below
ScrollView {
    id: root

    required property var panel
    required property string kind
    // "keybinds", "commands", "variables"
    required property string noun
    // Where Up goes from the first row
    property Item above: null
    property alias delegate: rows.delegate

    readonly property var file: root.panel.files?.[root.kind] ?? null
    property Item _revealing: null

    // A row the panel just added
    function added(index: int): void {
        const row = rows.itemAt(index)
        if (!row)
            return
        row.focusFirst()
        root.reveal(row)
    }

    // Below the fold; waits for the layout
    function reveal(item: Item): void {
        root._revealing = item
        revealTimer.restart()
    }

    clip: true
    contentWidth: availableWidth

    Timer {
        id: revealTimer

        interval: 30
        onTriggered: {
            const item = root._revealing
            if (!item)
                return
            const flick = root.contentItem
            const top = item.mapToItem(flick.contentItem, 0, 0).y
            const bottom = top + item.height
            if (top < flick.contentY)
                flick.contentY = Math.max(0, top - 8)
            else if (bottom > flick.contentY + flick.height)
                flick.contentY = Math.min(bottom - flick.height + 8, Math.max(0, flick.contentHeight - flick.height))
        }
    }

    ColumnLayout {
        width: root.availableWidth
        spacing: 2

        Text {
            visible: root.file !== null && (root.file.error !== "" || rows.count === 0)
            text: root.file?.error || "No " + root.noun + " yet"
            font.pixelSize: 13
            color: Theme.textDim
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: 24
            Layout.rightMargin: 24
            Layout.topMargin: 8
        }

        Repeater {
            id: rows

            model: root.panel.models[root.kind]
        }

        Text {
            visible: (root.file?.skipped ?? 0) > 0
            text: root.file ? root.file.skipped + " more " + (root.file.skipped === 1 ? root.noun.replace(/s$/, "") + " is" : root.noun + " are")
                + " written as code in the file. Open it to change " + (root.file.skipped === 1 ? "it." : "them.") : ""
            font.pixelSize: 12
            color: Theme.textDim
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: 24
            Layout.rightMargin: 24
            Layout.topMargin: 10
        }
    }
}
