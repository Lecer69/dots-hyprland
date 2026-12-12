pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.settings.data

// Do Not Disturb, and what each app's notifications may do
Singleton {
    id: root

    readonly property var settings: SettingsData.s.notifications

    // "all", "popup" (kept out of the center), "center" (no popup), "off"
    readonly property var modes: ["all", "popup", "center", "off"]
    readonly property var modeNames: ({ all: "All", popup: "Popup Only", center: "Center Only", off: "Off" })

    property real now: Date.now()

    // The bar's bell; turning the bell off sets no end
    readonly property bool manual: !SettingsData.s.general.notificationsEnabled
    readonly property bool timed: root.settings.dndUntil > root.now
    readonly property bool scheduled: root.settings.scheduleEnabled
        && root.now >= root.settings.scheduleSkipUntil
        && root._inWindow(new Date(root.now))
    // Critical notifications still pop up
    readonly property bool dnd: root.manual || root.timed || root.scheduled

    readonly property string dndText: root.manual ? "On"
        : root.timed ? "Until " + root._time(new Date(root.settings.dndUntil))
        : root.scheduled ? "Scheduled until " + root.minutesText(root.settings.scheduleTo)
        : "Off"

    // The schedule's end, else 07:00
    readonly property int morning: root.settings.scheduleEnabled ? root.settings.scheduleTo : 420

    Timer {
        interval: 10000
        running: true
        repeat: true
        onTriggered: root.now = Date.now()
    }

    function minutesText(minutes: int): string {
        return String(Math.floor(minutes / 60)).padStart(2, "0") + ":" + String(minutes % 60).padStart(2, "0");
    }

    function _time(d: date): string {
        const today = new Date(root.now).toDateString() === d.toDateString();
        return (today ? "" : "tomorrow, ") + Qt.formatTime(d, "hh:mm");
    }

    function _inWindow(d: date): bool {
        const from = root.settings.scheduleFrom;
        const to = root.settings.scheduleTo;
        const m = d.getHours() * 60 + d.getMinutes();
        if (from === to)
            return false;
        return from < to ? (m >= from && m < to) : (m >= from || m < to);
    }

    // The next time the clock shows these minutes
    function _next(minutes: int): real {
        const d = new Date();
        d.setHours(Math.floor(minutes / 60), minutes % 60, 0, 0);
        if (d.getTime() <= Date.now())
            d.setDate(d.getDate() + 1);
        return d.getTime();
    }

    function setDnd(on: bool): void {
        root.now = Date.now();
        if (on) {
            SettingsData.s.general.notificationsEnabled = false;
            return;
        }
        SettingsData.s.general.notificationsEnabled = true;
        root.settings.dndUntil = 0;
        // Off now, and the schedule takes over again from its next start
        if (root.scheduled)
            root.settings.scheduleSkipUntil = root._next(root.settings.scheduleTo);
    }

    function toggle(): void {
        root.setDnd(!root.dnd);
    }

    function dndFor(minutes: int): void {
        root.now = Date.now();
        SettingsData.s.general.notificationsEnabled = true;
        root.settings.dndUntil = root.now + minutes * 60000;
    }

    function dndUntilMorning(): void {
        root.now = Date.now();
        SettingsData.s.general.notificationsEnabled = true;
        root.settings.dndUntil = root._next(root.morning);
    }

    function mode(app: string): string {
        return root.settings.rules[app] ?? "all";
    }

    function setMode(app: string, mode: string): void {
        const rules = Object.assign({}, root.settings.rules);
        if (mode === "all")
            delete rules[app];
        else
            rules[app] = mode;
        root.settings.rules = rules;
    }

    function buttonsEnabled(app: string): bool {
        return !(root.settings.noButtonsApps ?? []).includes(app);
    }

    function setButtonsEnabled(app: string, on: bool): void {
        const off = (root.settings.noButtonsApps ?? []).filter(name => name !== app);
        if (!on) off.push(app);
        root.settings.noButtonsApps = off;
    }

    // For Settings to list
    function noteApp(app: string): void {
        if (app === "" || root.settings.knownApps.includes(app))
            return;
        root.settings.knownApps = root.settings.knownApps.concat([app]).sort((a, b) => a.localeCompare(b));
    }

    function forgetApp(app: string): void {
        root.setMode(app, "all");
        root.settings.knownApps = root.settings.knownApps.filter(a => a !== app);
    }
}
