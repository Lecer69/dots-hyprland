import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.settings.data
import qs.common

QtObject {
    id: root

    readonly property var _palette: [Theme.adapt("#89b4fa"), Theme.adapt("#a6e3a1"), Theme.adapt("#f9e2af"), Theme.adapt("#cba6f7"), Theme.adapt("#f38ba8"), Theme.adapt("#94e2d5"), Theme.adapt("#fab387"), Theme.adapt("#89dceb")]

    readonly property bool enabled: SettingsData.s.tracking.wellbeingEnabled
    property string activeApp: ""
    property string todayKey: Qt.formatDate(new Date(), "yyyy-MM-dd")
    property var sessionTotals: ({})
    property real currentAmount: 0
    property var history: ({})
    property bool _loaded: false
    property int _tickSeconds: 0

    // From the lock screen
    property bool locked: false
    // A fullscreen window can be watched or played without touching the keyboard
    readonly property bool _fullscreen: ToplevelManager.activeToplevel?.fullscreen ?? false
    readonly property bool away: root.locked || (root._idle.isIdle && !root._fullscreen)

    // Ignores inhibitors, as the bar's keep-awake button says nothing about who's there
    property IdleMonitor _idle: IdleMonitor {
        enabled: root.enabled
        respectInhibitors: false
        timeout: 300
        onIsIdleChanged: {
            if (isIdle && !root.locked && !root._fullscreen)
                root._takeBack(timeout);
        }
    }

    // The wait before counting as away was counted already
    function _takeBack(secs) {
        if (root.activeApp === "")
            return ;

        var t = root.sessionTotals;
        t[root.activeApp] = (t[root.activeApp] || 0) - secs;
        root.sessionTotals = t;
    }

    property Connections _hyprConn

    _hyprConn: Connections {
        function onRawEvent(event) {
            if (!root.enabled)
                return ;

            if (event.name === "activewindow") {
                var idx = event.data.indexOf(",");
                root.activeApp = idx >= 0 ? event.data.substring(0, idx) : event.data;
            }
        }

        target: Hyprland
    }

    onEnabledChanged: {
        if (!enabled) {
            activeApp = "";
            _flush();
        }
    }

    property Timer _ticker

    _ticker: Timer {
        interval: 1000
        repeat: true
        running: root._loaded && root.enabled
        onTriggered: {
            if (root.activeApp === "") {
                root.currentAmount = 0;
            } else if (!root.away) {
                var t = root.sessionTotals;
                t[root.activeApp] = (t[root.activeApp] || 0) + 1;
                root.sessionTotals = t; // reassigned to notify
                root.currentAmount = t[root.activeApp];
            }
            root._tickSeconds++;
            if (root._tickSeconds % 30 === 0)
                root._flush();

        }
    }

    // Atomic writes, done before setText returns, so a save on quit completes
    property FileView _store: FileView {
        path: Quickshell.env("HOME") + "/.config/lis/wellbeing.json"
        blockWrites: true
        printErrors: false

        onLoaded: root._load(text())
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound) root._load("{}")
            else console.warn("[wellbeing] can't read wellbeing.json:", FileViewError.toString(error))
        }
    }

    function _load(text) {
        try {
            root.history = JSON.parse(text);
        } catch (e) {
            root.history = {
            };
        }
        root._loaded = true;
    }

    function todayTotals() {
        var base = Object.assign({}, history[todayKey] || {});
        for (var app in sessionTotals) base[app] = (base[app] || 0) + sessionTotals[app]
        return base;
    }

    function weekTotals() {
        var out = {
        };
        var now = new Date();
        for (var i = 0; i < 7; i++) {
            var d = new Date(now);
            d.setDate(d.getDate() - i);
            var key = Qt.formatDate(d, "yyyy-MM-dd");
            var day = (key === todayKey) ? todayTotals() : (history[key] || {
            });
            for (var app in day) out[app] = (out[app] || 0) + day[app]
        }
        return out;
    }

    function monthTotals() {
        var out = {};
        var now = new Date();
        for (var d = 1; d <= now.getDate(); d++) {
            var key = Qt.formatDate(new Date(now.getFullYear(), now.getMonth(), d), "yyyy-MM-dd");
            var day = key === todayKey ? todayTotals() : (history[key] || {});
            for (var app in day) out[app] = (out[app] || 0) + day[app];
        }
        return out;
    }

    // Totals for one day ("yyyy-MM-dd")
    function dayTotals(dayKey) {
        if (dayKey === todayKey)
            return todayTotals();

        return history[dayKey] || {
        };
    }

    // The current week's 7 dates
    function weekDays() {
        var now = new Date();
        var dow = now.getDay(); // 0 = Sunday
        var mondayOffset = (dow === 0) ? -6 : (1 - dow);
        var monday = new Date(now);
        monday.setDate(monday.getDate() + mondayOffset);

        var out = [];
        for (var i = 0; i < 7; i++) {
            var d = new Date(monday);
            d.setDate(d.getDate() + i);
            var key = Qt.formatDate(d, "yyyy-MM-dd");
            var isToday = key === todayKey;
            var dayData = isToday ? todayTotals() : (history[key] || {
            });
            var recorded = isToday || Object.keys(dayData).length > 0;
            out.push({
                "key": key,
                "label": Qt.formatDate(d, "ddd"),
                "dayNum": Qt.formatDate(d, "d"),
                "date": d,
                "isToday": isToday,
                "hasData": recorded
            });
        }
        return out;
    }

    function format(secs) {
        if (!secs || secs <= 0)
            return "0s";

        if (secs < 60)
            return secs + "s";

        if (secs < 3600)
            return Math.floor(secs / 60) + "m";

        var h = Math.floor(secs / 3600);
        var m = Math.floor((secs % 3600) / 60);
        return m > 0 ? (h + "h " + m + "m") : (h + "h");
    }

    function sortedApps(totalsObj) {
        var arr = [];
        for (var k in totalsObj) if (totalsObj[k] > 0) {
            arr.push({
            "name": k,
            "amount": totalsObj[k]
        });
        }
        arr.sort(function(a, b) {
            return b.amount - a.amount;
        });
        return arr;
    }

    function appColor(name) {
        if (!name || name.length === 0) return Theme.adapt("#89b4fa")
        var hash = 0
        for (var i = 0; i < name.length; i++)
            hash = (hash * 31 + name.charCodeAt(i)) & 0x7fffffff
        return _palette[hash % _palette.length]
    }

    function _flush() {
        // Never overwrite a file that hasn't been read
        if (!_loaded)
            return ;

        var snap = root.history;
        var day = Object.assign({}, snap[root.todayKey] || {});
        for (var app in root.sessionTotals) day[app] = Math.max(0, (day[app] || 0) + root.sessionTotals[app])
        snap = Object.assign({}, snap);
        snap[root.todayKey] = day;

        // Keep two months
        var cutoff = new Date();
        cutoff.setDate(cutoff.getDate() - 62);
        for (var k in snap) {
            if (new Date(k) < cutoff)
                delete snap[k];

        }
        root._store.setText(JSON.stringify(snap));
        root.history = snap;
        root.sessionTotals = {};
        root.todayKey = Qt.formatDate(new Date(), "yyyy-MM-dd");
    }

    onActiveAppChanged: {
        currentAmount = activeApp !== "" ? (sessionTotals[activeApp] || 0) : 0;
    }

    Component.onDestruction: {
        _flush();
    }
}