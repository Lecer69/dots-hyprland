import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.common
import qs.settings.data

Rectangle {
    id: card

    property bool isOpen: false
    property string initialQuery: ""

    signal closeRequested()

    property string query: ""
    property bool isClipboard: query.startsWith(":")
    property bool isEmoji: query.startsWith(";")
    property bool isWeb: query.startsWith("?")
    readonly property bool isPrefixed: isClipboard || isEmoji || isWeb

    property string cleanQuery: isPrefixed ? query.slice(1) : query

    // Picked: the card swells and fades instead of folding up
    property bool launching: false

    onIsOpenChanged: {
        if (!isOpen) return
        launching = false
        resultsList.chosen = false
        recentIds = RecentApps.ids
        query = initialQuery
        searchBar.setQuery(initialQuery)
        resultsList.resetLaunch()
        Qt.callLater(resultsList.resetSelection)
    }

    // Emptied once faded, so it closes as it looked
    onOpacityChanged: {
        if (isOpen || opacity > 0) return
        query = ""
        launching = false
        resultsList.chosen = false
        resultsList.resetLaunch()
    }

    // After the results have updated
    onQueryChanged: Qt.callLater(resultsList.resetSelection)

    onInitialQueryChanged: {
        if (isOpen) {
            query = initialQuery
            searchBar.setQuery(initialQuery)
        }
    }

    // So the clipboard view opens with the history there
    Component.onCompleted: ClipboardHistory.refresh()

    onIsClipboardChanged: {
        if (isClipboard)
            ClipboardHistory.refresh()
    }

    property var emojiList: []

    FileView {
        id: emojiFileView
        path: Qt.resolvedUrl("../scripts/fuzzel-emoji.sh")
        onLoadedChanged: {
            const lines = emojiFileView.text().split("\n")
            const dataIndex = lines.indexOf("### DATA ###")

            if (dataIndex === -1) return

            card.emojiList = lines
                .slice(dataIndex + 1)
                .filter(l => l.trim() !== "")
                .map(l => l.trim())
        }
    }

    onIsEmojiChanged: {
        if (isEmoji && emojiList.length === 0)
            emojiFileView.reload()
    }

    function evalMath(expr) {
        if (expr.trim() === "") return null

        // "20% of 300"
        const percent = /^\s*([\d.]+)\s*%\s*of\s*([\d.]+)\s*$/i.exec(expr)
        if (percent) expr = percent[1] + "/100*" + percent[2]

        if (!/^[\d\s\+\-\*\/\%\^\(\)\.sqrtceilfloorlognabsroundpiePIE]+$/i.test(expr)) return null

        try {
            // Math functions to their JS names; log is base 10, ln natural
            const sanitized = expr
                .replace(/sqrt/gi, "Math.sqrt")
                .replace(/ceil/gi,  "Math.ceil")
                .replace(/floor/gi, "Math.floor")
                .replace(/round/gi, "Math.round")
                .replace(/\blog\b/gi, "Math.log10")
                .replace(/\bln\b/gi,  "Math.log")
                .replace(/abs/gi,   "Math.abs")
                .replace(/\bpi\b/gi, "Math.PI")
                .replace(/\be\b/g,   "Math.E")
                .replace(/\^/g,     "**")
            const result = Function('"use strict"; return (' + sanitized + ')')()
            if (typeof result !== "number" || !isFinite(result)) return null

            const rounded = parseFloat(result.toPrecision(10))
            return String(rounded)
        } catch(e) {
            return null
        }
    }

    property string mathResult: {
        if (isPrefixed) return ""
        return evalMath(cleanQuery) ?? conversionResult
    }

    property var mathResults: {
        if (mathResult === "") return []
        return [{ isMath: true, result: mathResult, expression: cleanQuery }]
    }

    // "5 km to mi", "10 usd to eur": qalc, without mixed units
    readonly property var conversion: {
        if (isPrefixed) return null
        const m = /^\s*([-\d.]+\s*[^\s\d][^]*?)\s+to\s+([^\s]+)\s*$/i.exec(cleanQuery)
        return m ? m[1] + " to -" + m[2] : null
    }
    property string conversionResult: ""

    onConversionChanged: {
        conversionResult = ""
        if (conversion) qalcDebounce.restart()
    }

    Timer {
        id: qalcDebounce
        interval: 120
        onTriggered: {
            qalc.running = false
            if (!card.conversion) return
            qalc.asked = card.conversion
            qalc.command = ["qalc", "-defaults", "-t", card.conversion]
            qalc.running = true
        }
    }

    Process {
        id: qalc

        property string asked: ""

        stdout: StdioCollector {
            onStreamFinished: {
                const result = text.trim()
                // Unknown names come back as products of odd units
                const odd = /[·×²³]|\bB\b/.test(result) && !/[·×²³]|\bB\b/.test(qalc.asked)
                if (qalc.asked === card.conversion && result !== "" && /\d/.test(result) && !odd && !result.includes("\n"))
                    card.conversionResult = result
            }
        }
    }

    readonly property ShellActions shellActions: ShellActions {}

    property var webResults: {
        const q = cleanQuery.trim()
        if (!isWeb || q === "") return []
        return [{ isAction: true, label: q, info: "Search the Web", icon: "../icons/overview/search.svg", tint: true,
            run: () => Quickshell.execDetached(["xdg-open", "https://duckduckgo.com/?q=" + encodeURIComponent(q)]) }]
    }

    // A typed address, opened in the browser
    property var urlResults: {
        const q = cleanQuery.trim()
        if (isPrefixed || q.includes(" ")) return []
        const url = /^https?:\/\/\S+$/i.test(q) ? q
            : /^(www\.)?[a-z0-9-]+(\.[a-z0-9-]+)*\.(com|org|net|io|dev|app|ir|co|uk|de|ai|me|gg|tv|xyz|edu|gov|info|so|sh|fm|to|ly)(:\d+)?(\/\S*)?$/i.test(q) ? "https://" + q
            : ""
        if (url === "") return []
        return [{ isAction: true, label: url, info: "Open", icon: "../icons/overview/search.svg", tint: true, run: () => Quickshell.execDetached(["xdg-open", url]) }]
    }

    property var actionResults: isPrefixed ? [] : shellActions.search(cleanQuery)

    function scoreApp(e, q) {
        const name = (e.name ?? "").toLowerCase()
        const generic = (e.genericName ?? "").toLowerCase()

        if (name === q) return 1000
        if (name.startsWith(q)) return 100
        if (name.split(/[\s\-_]/).some(w => w.startsWith(q))) return 50
        if (name.includes(q)) return 10
        if (generic.startsWith(q)) return 8
        if (generic.includes(q)) return 3
        return 0
    }

    // Taken on open, so a launch doesn't reorder the list while it fades
    property var recentIds: []

    property var appResults: {
        if (isPrefixed) return []
        const q = cleanQuery.toLowerCase().trim()
        if (q === "") return RecentApps.entries(recentIds)
        return (DesktopEntries.applications?.values ?? [])
            .map(e => ({ entry: e, score: scoreApp(e, q) }))
            .filter(x => x.score > 0)
            .sort((a, b) => b.score - a.score)
            .map(x => x.entry)
            .slice(0, 30)
    }

    property var settingResults: {
        if (isPrefixed || cleanQuery.trim().length < 2) return []
        return SettingsIndex.search(SettingsIndex.entries, cleanQuery).slice(0, 5)
    }

    // The whole history; the list only makes rows on screen
    property var clipResults: {
        if (!isClipboard) return []
        return ClipboardHistory.filter(cleanQuery)
    }

    property var emojiResults: {
        if (!isEmoji) return []
        const q = cleanQuery.toLowerCase().trim()
        if (q === "") return emojiList.slice(0, 120)
        return emojiList.filter(e => e.toLowerCase().includes(q)).slice(0, 120)
    }

    // Shell actions go before apps that match less well
    property var appAndActionResults: {
        const q = cleanQuery.toLowerCase().trim()
        const strongApps = appResults.filter(e => scoreApp(e, q) >= 100)
        const weakApps = appResults.filter(e => scoreApp(e, q) < 100)
        const strongActions = actionResults.filter(a => a.score >= 90)
        const weakActions = actionResults.filter(a => a.score < 90)
        return q === "" ? appResults : [...strongApps, ...strongActions, ...weakApps, ...weakActions]
    }

    property var results: {
        if (isClipboard) return clipResults
        if (isEmoji)     return emojiResults
        if (isWeb)       return webResults
        return [...urlResults, ...mathResults, ...appAndActionResults, ...settingResults]
    }

    width: 520
    height: col.implicitHeight + 16
    color: Theme.panelSurface
    radius: 12
    border.color: Theme.border
    border.width: 1

    opacity: isOpen ? 1 : 0
    scale: isOpen ? 1 : launching ? 1.04 : 0.95
    transformOrigin: launching ? Item.Center : Item.Top
    transform: Translate {
        y: card.isOpen || card.launching ? 0 : -12
        Behavior on y { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    }
    // Held a moment longer on launch, so the icon zoom shows
    Behavior on opacity {
        NumberAnimation {
            duration: card.launching ? 320 : 180
            easing.type: card.launching ? Easing.InQuad : Easing.OutCubic
        }
    }
    Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

    ColumnLayout {
        id: col
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            topMargin: 8
            leftMargin: 8
            rightMargin: 8
        }
        spacing: 4

        SearchBar {
            id: searchBar
            Layout.fillWidth: true
            isClipboard: card.isClipboard
            isEmoji: card.isEmoji
            isOpen: card.isOpen
            onQueryChanged: q => card.query = q
            onEnterPressed: resultsList.activateCurrentItem()
            onArrowUp:      resultsList.moveUp()
            onArrowDown:    resultsList.moveDown()
            onDeleteRequested: resultsList.deleteCurrentItem()
            onCloseRequested: card.closeRequested()
        }

        ResultsList {
            id: resultsList
            Layout.fillWidth: true
            results: card.results
            isClipboard: card.isClipboard
            isEmoji: card.isEmoji
            onActivated: {
                card.launching = true
                card.closeRequested()
            }
        }
    }
}
