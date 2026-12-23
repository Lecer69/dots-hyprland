// this utility class is from end-4
pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    property bool sloppySearch: true
    property real scoreThreshold: 0.2

    property var substitutions: ({
        "code-url-handler": "visual-studio-code",
        "Code": "visual-studio-code",
        "gnome-tweaks": "org.gnome.tweaks",
        "pavucontrol-qt": "pavucontrol",
        "wps": "wps-office2019-kprometheus",
        "wpsoffice": "wps-office2019-kprometheus",
        "footclient": "foot",
    })

    property var regexSubstitutions: [
        {
            "regex": /^steam_app_(\d+)$/,
            "replace": "steam_icon_$1"
        },
        {
            "regex": /ts3client_linux.*/,
            "replace": "teamspeak3"
        },
        {
            "regex": /Minecraft.*/,
            "replace": "minecraft"
        },
        {
            "regex": /.*polkit.*/,
            "replace": "system-lock-screen"
        },
        {
            "regex": /gcr.prompter/,
            "replace": "system-lock-screen"
        }
    ]

    // Deduped, or icons show twice; rebuilt once per desktop entry scan
    property var list: []
    property var preppedNames: []
    property var preppedIcons: []
    property var iconCache: new Map()
    property bool _refreshQueued: false

    Connections {
        target: DesktopEntries.applications

        function onValuesChanged() {
            root._queueRefresh();
        }
    }

    Component.onCompleted: root._refresh()

    // A rescan emits many changes; collapse them into one rebuild
    function _queueRefresh(): void {
        if (root._refreshQueued)
            return;
        root._refreshQueued = true;
        Qt.callLater(() => root._refresh());
    }

    function _refresh(): void {
        root._refreshQueued = false;
        const seen = new Set();
        const apps = [];
        for (const app of DesktopEntries.applications.values) {
            if (seen.has(app.id))
                continue;
            seen.add(app.id);
            apps.push(app);
        }
        root.list = apps;
        root.preppedNames = apps.map(a => ({
            name: Fuzzy.prepare(`${a.name} `),
            entry: a
        }));
        root.preppedIcons = apps.map(a => ({
            name: Fuzzy.prepare(`${a.icon} `),
            entry: a
        }));
        root.iconCache = new Map();
    }

    function fuzzyQuery(search: string): var { // list<DesktopEntry> doesn't work here
        if (root.sloppySearch) {
            const results = root.list.map(obj => ({
                entry: obj,
                score: Levendist.computeScore(obj.name.toLowerCase(), search.toLowerCase())
            })).filter(item => item.score > root.scoreThreshold)
                .sort((a, b) => b.score - a.score)
            return results
                .map(item => item.entry)
        }

        return Fuzzy.go(search, root.preppedNames, {
            all: true,
            key: "name"
        }).map(r => {
            return r.obj.entry
        });
    }

    function iconExists(iconName) {
        if (!iconName || iconName.length == 0) return false;
        return (Quickshell.iconPath(iconName, true).length > 0) 
            && !iconName.includes("image-missing");
    }

    function getReverseDomainNameAppName(str) {
        return str.split('.').slice(-1)[0]
    }

    function getKebabNormalizedAppName(str) {
        return str.toLowerCase().replace(/\s+/g, "-");
    }

    function getUndescoreToKebabAppName(str) {
        return str.toLowerCase().replace(/_/g, "-");
    }

    function guessIcon(str) {
        if (!str || str.length == 0) return "image-missing";

        const cached = root.iconCache.get(str);
        if (cached !== undefined)
            return cached;
        const icon = root._guessIcon(str);
        root.iconCache.set(str, icon);
        return icon;
    }

    function _guessIcon(str) {
        // Hardcoded fixes when those apps' entries are installed
        if (str === "v2rayN" || str === "v2rayN-bin" || str === "xray") {
            const icon = DesktopEntries.byId("v2rayN-bin")?.icon
            if (icon) return icon
        }

        if (str?.toLowerCase().includes("osu")) {
            const icon = DesktopEntries.byId("osu-lazer")?.icon
            if (icon) return icon
        }

        if (str === "AppRun") {
            for (const id of ["Navicat.Premium.18", "Navicat.Premium.16"]) {
                const appImageEntry = DesktopEntries.byId(id)
                if (appImageEntry && iconExists(appImageEntry.icon)) return appImageEntry.icon
            }
        }

        const entry = DesktopEntries.byId(str);
        if (entry) return entry.icon;

        if (root.substitutions[str]) return root.substitutions[str];
        if (root.substitutions[str.toLowerCase()]) return root.substitutions[str.toLowerCase()];

        for (let i = 0; i < root.regexSubstitutions.length; i++) {
            const substitution = root.regexSubstitutions[i];
            const replacedName = str.replace(
                substitution.regex,
                substitution.replace,
            );
            if (replacedName != str) return replacedName;
        }

        if (iconExists(str)) return str;


        const lowercased = str.toLowerCase();
        if (iconExists(lowercased)) return lowercased;

        const reverseDomainNameAppName = getReverseDomainNameAppName(str);
        if (iconExists(reverseDomainNameAppName)) return reverseDomainNameAppName;

        const lowercasedDomainNameAppName = reverseDomainNameAppName.toLowerCase();
        if (iconExists(lowercasedDomainNameAppName)) return lowercasedDomainNameAppName;

        const kebabNormalizedGuess = getKebabNormalizedAppName(str);
        if (iconExists(kebabNormalizedGuess)) return kebabNormalizedGuess;

        const undescoreToKebabGuess = getUndescoreToKebabAppName(str);
        if (iconExists(undescoreToKebabGuess)) return undescoreToKebabGuess;

        const heuristicEntry = DesktopEntries.heuristicLookup(str);
        if (heuristicEntry && iconExists(heuristicEntry.icon)) return heuristicEntry.icon;

        const iconSearchResults = Fuzzy.go(str, root.preppedIcons, {
            all: true,
            key: "name"
        }).map(r => {
            return r.obj.entry
        });
        if (iconSearchResults.length > 0) {
            const guess = iconSearchResults[0].icon
            if (iconExists(guess)) return guess;
        }

        const nameSearchResults = root.fuzzyQuery(str);
        if (nameSearchResults.length > 0) {
            const guess = nameSearchResults[0].icon
            if (iconExists(guess)) return guess;
        }

        return "application-x-executable";
    }
}
