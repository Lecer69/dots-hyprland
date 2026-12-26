import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.common
import qs.settings.data

// Parallelogram preset carousel; the desktop follows the selection
Item {
    id: root

    property bool shown: false
    property string screenName: ""
    readonly property bool picking: presetEditor.picking
    readonly property Item initialFocus: carousel
    readonly property var presetGroups: WallpaperService.presetGroups
    readonly property var presets: WallpaperService.presetsInGroup(root.currentGroup)
    readonly property var media: WallpaperService.media
    readonly property string targetMonitor: root.screenName !== ""
        ? root.screenName
        : (Hyprland.focusedMonitor?.name ?? Quickshell.screens[0]?.name ?? "")
    readonly property var targetScreenObj: Quickshell.screens.find(s => s.name === root.targetMonitor) ?? null
    readonly property var settings: SettingsData.s.wallpaper ?? ({})

    signal closed()

    property string mode: "presets"
    property string currentGroup: ""
    property var _groupMemory: ({})
    property real scroll: 0
    property real scrollTarget: 0
    property bool animateScroll: true
    property bool presetEditorOpen: false
    property bool closing: false
    property real wheelAccum: 0
    property var snapshot: ({})
    property real reveal: 0
    property real _revealDuration: 420
    property string _pendingEditorPath: ""
    property string _backPath: ""
    property int _front: -1
    property int _pendingFront: -1
    property bool _hasBack: false
    property string _backAUrl: ""
    property string _backBUrl: ""
    property string _fullAUrl: ""
    property string _fullBUrl: ""
    property int _fullFront: -1
    property int _pendingFull: -1
    property string _snapshotPresetPath: ""
    property string _snapshotTargetPath: ""
    property string hoveredCardKey: ""

    readonly property int transitionMs: Math.max(80, Math.min(600, root.settings.transitionMs ?? 260))
    readonly property int visibleSlices: Math.max(1, Math.min(8, root.settings.visibleSlices ?? 6))
    readonly property real skewRatio: Math.max(0, Math.min(0.45, (root.settings.skewPercent ?? 25) / 100))
    readonly property int cornerRadius: Math.max(0, Math.min(24, root.settings.cornerRadius ?? 6))
    readonly property real cardPad: 12

    readonly property var entries: root.mode === "presets" ? root.presets : root.media
    readonly property int itemCount: root.entries.length
    readonly property int selectedIndex: root.itemCount === 0 ? 0 : root.wrapIndex(Math.round(root.scrollTarget))
    readonly property int groupIndex: Math.max(0, root.presetGroups.findIndex(g => g.name === root.currentGroup))
    readonly property bool hasGroups: root.presetGroups.length > 1
    readonly property var selectedEntry: root.entries[root.selectedIndex] ?? null
    readonly property string activeTargetPath: root.targetMonitor === "" ? "" : WallpaperService.wallpaperFor(root.targetMonitor)
    readonly property string previewTargetPath: root.previewPathFor(root.targetScreenObj ?? root.targetMonitor)
    readonly property var screenList: WallpaperService.screenList()

    readonly property real screenW: Math.max(1, root.width)
    readonly property real screenH: Math.max(1, root.height)
    readonly property real decodeDim: Math.max(1920, root.screenW, root.screenH)
    readonly property real aspect: (root.targetScreenObj && root.targetScreenObj.width > 0 && root.targetScreenObj.height > 0)
        ? root.targetScreenObj.width / root.targetScreenObj.height : 16 / 9
    readonly property real sliceBodyRatio: Math.min(0.45, root.aspect * 0.65)
    readonly property real overlapRatio: root.sliceBodyRatio * (0.24 / 0.45)
    readonly property real sliceStepRatio: root.sliceBodyRatio - root.overlapRatio
    readonly property int maxSideCount: root.itemCount <= 1 ? 0 : Math.min(root.visibleSlices, Math.ceil((root.itemCount - 1) / 2))

    readonly property real cardHeight: {
        const widthUnits = root.aspect + 2 * root.maxSideCount * root.sliceStepRatio + root.skewRatio;
        const factor = root.settings.deckSize === "small" ? 0.38
            : root.settings.deckSize === "large" ? 0.52 : 0.45;
        return Math.max(120, Math.min(root.screenH * factor, (root.screenW - 120) / Math.max(0.1, widthUnits)));
    }
    readonly property real selectedBody: root.cardHeight * root.aspect
    readonly property real sliceBody: root.cardHeight * root.sliceBodyRatio
    readonly property real overlap: root.cardHeight * root.overlapRatio
    readonly property real sliceStep: root.cardHeight * root.sliceStepRatio
    readonly property real firstStep: (root.selectedBody + root.sliceBody) / 2 - root.overlap
    readonly property real skew: root.cardHeight * root.skewRatio
    readonly property real deckTop: Math.round((root.height - root.cardHeight) / 2 - Math.max(18, root.height * 0.03))
    readonly property real maxRest: root.itemCount <= 1 ? 0 : Math.floor(root.itemCount / 2)
    readonly property bool allFit: root.maxRest <= root.visibleSlices
    readonly property real edgeStart: root.allFit ? root.maxRest : root.visibleSlices - 0.5
    readonly property real edgeEnd: root.allFit ? root.maxRest + 0.5 : root.visibleSlices + 0.5
    readonly property bool virtualWrap: root.itemCount > 1 && root.itemCount <= 2 * root.visibleSlices
    readonly property real scrollMod: {
        const n = root.itemCount;
        if (n <= 0)
            return 0;
        return root.scroll - Math.floor(root.scroll / n) * n;
    }
    readonly property var cardModels: {
        const out = [];
        const n = root.itemCount;
        if (n === 0)
            return out;
        if (!root.virtualWrap) {
            for (let i = 0; i < n; i++)
                out.push({ key: String(i), entry: root.entries[i], entryIndex: i, copy: 0, virtualized: false });
            return out;
        }
        for (let copy = -1; copy <= 1; copy++) {
            for (let i = 0; i < n; i++)
                out.push({ key: i + ":" + copy, entry: root.entries[i], entryIndex: i, copy: copy, virtualized: true });
        }
        return out;
    }

    readonly property var monitorItems: {
        const out = [];
        for (const s of root.screenList) {
            let path = "";
            if (root.mode === "presets" && root.selectedEntry?.preset)
                path = WallpaperService.resolveWallpaper(root.selectedEntry.wallpapers ?? {}, s);
            else if (root.mode === "images" && root.selectedEntry)
                path = s.name === root.targetMonitor ? root.selectedEntry.path : WallpaperService.wallpaperFor(s.name);
            else
                path = WallpaperService.wallpaperFor(s.name);
            out.push({
                name: s.name,
                path: path,
                width: s.width,
                height: s.height,
                highlighted: s.name === root.targetMonitor,
                missing: path !== "" && WallpaperService.isMissing(path)
            });
        }
        return out;
    }

    function wrapIndex(i: int): int {
        const n = root.itemCount;
        if (n === 0)
            return 0;
        return ((i % n) + n) % n;
    }

    function groupLabel(name: string): string {
        return name === "" ? "Ungrouped" : name;
    }

    function selectPresetPath(path: string, group: string): bool {
        if (path === "")
            return false;
        const name = (group ?? "").trim();
        const list = WallpaperService.presetsInGroup(name);
        const index = list.findIndex(e => e.path === path);
        if (index < 0)
            return false;
        if (root.currentGroup !== name)
            root.currentGroup = name;
        root.setPosition(index, false);
        return true;
    }

    function switchGroup(delta: int): void {
        if (root.closing || root.mode !== "presets")
            return;
        const groups = root.presetGroups;
        if (groups.length < 2)
            return;
        const current = groups.findIndex(g => g.name === root.currentGroup);
        const next = (((current < 0 ? 0 : current) + delta) % groups.length + groups.length) % groups.length;
        const memory = Object.assign({}, root._groupMemory);
        memory[root.currentGroup] = root.selectedEntry?.path ?? "";
        root._groupMemory = memory;
        const name = groups[next].name;
        root.currentGroup = name;
        const list = WallpaperService.presetsInGroup(name);
        const wanted = memory[name] ?? "";
        const index = list.findIndex(e => e.path === wanted);
        root.setPosition(index >= 0 ? index : 0, false);
        root.queueApply();
    }

    function easeOut(t: real): real {
        const c = Math.max(0, Math.min(1, t));
        return 1 - Math.pow(1 - c, 3);
    }

    // Wrapped distance from the selection, in slides
    function slotDistance(index: int): real {
        const n = root.itemCount;
        if (n <= 1)
            return 0;
        const raw = index - root.scroll;
        return raw - Math.floor(raw / n + 0.5) * n;
    }

    function _cardAt(px: real, py: real): var {
        let best = null;
        for (let i = cardRepeater.count - 1; i >= 0; i--) {
            const item = cardRepeater.itemAt(i);
            if (!item || !item.visible || item.opacity <= 0.001 || !item.containsPoint(px, py))
                continue;
            if (!best || item.z > best.z || (item.z === best.z && item.ad < best.ad))
                best = item;
        }
        return best;
    }

    function _updateHover(px: real, py: real): void {
        const item = px < 0 || py < 0 ? null : root._cardAt(px, py);
        root.hoveredCardKey = item ? item.cardKey : "";
    }

    function pathForEntry(entry: var): string {
        if (!entry)
            return "";
        if (entry.preset) {
            const screen = WallpaperService.screenByName(root.targetMonitor) ?? { name: root.targetMonitor };
            return WallpaperService.resolveWallpaper(entry.wallpapers ?? {}, screen);
        }
        return entry.path ?? "";
    }

    function previewPathFor(screen: var): string {
        const entry = root.selectedEntry;
        let path = "";
        if (root.mode === "presets" && entry?.preset)
            path = WallpaperService.resolveWallpaper(entry.wallpapers ?? {}, screen);
        else if (root.mode === "images" && entry)
            path = entry.path ?? "";
        if (path !== "" && !WallpaperService.isMissing(path))
            return path;
        const name = typeof screen === "string" ? screen : (screen?.name ?? "");
        return name === "" ? "" : WallpaperService.wallpaperFor(name);
    }

    function setPosition(pos: real, animate: bool): void {
        root.scrollTarget = pos;
        if (animate) {
            root.scroll = pos;
        } else {
            root.animateScroll = false;
            root.scroll = pos;
            root.animateScroll = true;
        }
    }

    function goToIndex(index: int, animate: bool): void {
        const n = root.itemCount;
        if (n === 0) {
            root.setPosition(0, false);
            return;
        }
        const i = ((index % n) + n) % n;
        if (!animate) {
            root.setPosition(i, false);
            return;
        }
        const base = Math.round(root.scrollTarget);
        const baseIndex = root.wrapIndex(base);
        let delta = i - baseIndex;
        if (delta > n / 2)
            delta -= n;
        else if (delta < -n / 2)
            delta += n;
        root.setPosition(base + delta, true);
    }

    function step(delta: int): void {
        if (root.closing || root.itemCount === 0)
            return;
        root.setPosition(Math.round(root.scrollTarget) + delta, true);
        root.queueApply();
    }

    function queueApply(): void {
        if (root.itemCount === 0)
            return;
        applyTimer.restart();
    }

    function applyNow(): void {
        applyTimer.stop();
        if (!root.selectedEntry)
            return;
        if (root.mode === "presets")
            WallpaperService.applyEntry(root.selectedEntry);
        else
            WallpaperService.applyToAll(root.selectedEntry.path);
    }

    function syncSelectionFromCurrent(): void {
        if (root.mode === "presets") {
            const groups = root.presetGroups;
            const entry = WallpaperService.matchingPresetEntry();
            if (entry) {
                const group = (entry.group ?? "").trim();
                const list = WallpaperService.presetsInGroup(group);
                const index = list.findIndex(e => e.path === entry.path);
                if (index >= 0) {
                    if (root.currentGroup !== group)
                        root.currentGroup = group;
                    root.setPosition(index, false);
                    return;
                }
            }
            if (groups.length === 0) {
                if (root.currentGroup !== "")
                    root.currentGroup = "";
                root.setPosition(0, false);
                return;
            }
            const oldGroup = root.currentGroup;
            if (!groups.some(g => g.name === oldGroup))
                root.currentGroup = groups[0].name;
            const list = WallpaperService.presetsInGroup(root.currentGroup);
            if (list.length === 0) {
                root.setPosition(0, false);
                return;
            }
            const remembered = root._groupMemory[root.currentGroup] ?? "";
            const memoryIndex = list.findIndex(e => e.path === remembered);
            if (memoryIndex >= 0) {
                root.setPosition(memoryIndex, false);
                return;
            }
            root.setPosition(oldGroup === root.currentGroup
                ? Math.min(root.selectedIndex, list.length - 1) : 0, false);
            return;
        }
        if (root.itemCount === 0) {
            root.setPosition(0, false);
            return;
        }
        const path = WallpaperService.wallpaperFor(root.targetMonitor);
        const index = root.media.findIndex(e => e.path === path);
        if (index >= 0) {
            root.goToIndex(index, false);
            return;
        }
        root.goToIndex(Math.min(root.selectedIndex, root.itemCount - 1), false);
    }

    function shuffle(): void {
        if (root.closing || root.itemCount === 0)
            return;
        let next = root.selectedIndex;
        if (root.itemCount > 1) {
            while (next === root.selectedIndex)
                next = Math.floor(Math.random() * root.itemCount);
        }
        root.goToIndex(next, true);
        root.queueApply();
        Qt.callLater(() => {
            if (root.shown && !root.presetEditorOpen && !root.closing)
                carousel.forceActiveFocus();
        });
    }

    function setMode(nextMode: string): void {
        if (root.closing || root.mode === nextMode)
            return;
        applyTimer.stop();
        root.mode = nextMode;
        root.wheelAccum = 0;
        root.hoveredCardKey = "";
        root.syncSelectionFromCurrent();
        root.applyNow();
        root._updateBackdrop();
        Qt.callLater(() => {
            if (root.shown && !root.presetEditorOpen && !root.closing)
                carousel.forceActiveFocus();
        });
    }

    function commitSelected(allMonitors: bool): void {
        if (root.closing)
            return;
        if (!root.selectedEntry) {
            root.cancelAndClose();
            return;
        }
        applyTimer.stop();
        if (root.mode === "images") {
            WallpaperService.commitImageSelection(root.selectedEntry.path, root.targetMonitor, allMonitors, root.snapshot);
        } else {
            WallpaperService.applyEntry(root.selectedEntry);
        }
        root.startCloseAnimation();
    }

    function startCloseAnimation(): void {
        if (root.closing)
            return;
        root.closing = true;
        root._revealDuration = 220;
        root.reveal = 0;
        closeTimer.restart();
    }

    function cancelAndClose(): void {
        if (root.closing)
            return;
        applyTimer.stop();
        WallpaperService.restoreWallpapers(root.snapshot);
        root.startCloseAnimation();
    }

    function openPresetEditor(entry: var): void {
        if (root.closing || root.picking)
            return;
        root.applyNow();
        root.presetEditorOpen = true;
        presetEditor.open(entry, entry === null && root.mode === "presets" ? root.currentGroup : "");
    }

    function closeEditor(): void {
        if (root.presetEditorOpen)
            presetEditor.requestClose();
    }

    function _handlePresetsChanged(): void {
        if (!root.shown || root.presetEditorOpen)
            return;
        if (root._pendingEditorPath !== "") {
            const pendingPath = root._pendingEditorPath;
            const pending = WallpaperService.presets.find(e => e.path === pendingPath);
            if (pending && pending.enabled !== false) {
                root._pendingEditorPath = "";
                root.selectPresetPath(pendingPath, pending.group ?? "");
                root.applyNow();
            } else if (pending) {
                root._pendingEditorPath = "";
                root.syncSelectionFromCurrent();
            }
            return;
        }
        if (root.mode === "presets") {
            if (root.presetGroups.length === 0) {
                if (root.currentGroup !== "")
                    root.currentGroup = "";
                root.setPosition(0, false);
                return;
            }
            const selectedPath = root.selectedEntry?.path ?? "";
            if (selectedPath !== "") {
                const index = root.presets.findIndex(e => e.path === selectedPath);
                if (index >= 0) {
                    root.goToIndex(index, false);
                    return;
                }
            }
            root.syncSelectionFromCurrent();
        }
    }

    function onEditorClosed(path: string, group: string): void {
        root.presetEditorOpen = false;
        applyTimer.stop();
        if (path !== "") {
            if (root.selectPresetPath(path, group)) {
                root._pendingEditorPath = "";
                root.applyNow();
            } else if (WallpaperService.presets.some(e => e.path === path && e.enabled === false)) {
                root._pendingEditorPath = "";
                root.syncSelectionFromCurrent();
            } else {
                root._pendingEditorPath = path;
            }
        } else {
            root._pendingEditorPath = "";
            root.syncSelectionFromCurrent();
        }
        root._updateBackdrop();
        Qt.callLater(() => {
            if (root.shown && !root.presetEditorOpen)
                carousel.forceActiveFocus();
        });
    }

    function _updateBackdrop(): void {
        const path = root.previewTargetPath;
        if (path === "" || WallpaperService.isMissing(path))
            return;
        if (path === root._backPath && root._hasBack)
            return;
        root._backPath = path;
        const preview = WallpaperService.previewUrl(path);
        const full = WallpaperService.fileUrl(path);
        const next = root._front === 0 ? 1 : 0;
        root._pendingFront = next;
        if (next === 0)
            root._backAUrl = preview;
        else
            root._backBUrl = preview;
        Qt.callLater(() => root._settlePreview(next));
        const fullNext = root._pendingFull !== -1 ? root._pendingFull : (root._fullFront === 0 ? 1 : 0);
        root._pendingFull = fullNext;
        if (fullNext === 0)
            root._fullAUrl = full;
        else
            root._fullBUrl = full;
        Qt.callLater(() => root._settleFull(fullNext));
        root._hasBack = true;
    }

    function _settlePreview(side: int): void {
        if (root._pendingFront !== side)
            return;
        const image = side === 0 ? backA : backB;
        if (image.status !== Image.Ready)
            return;
        root._front = side;
        root._pendingFront = -1;
    }

    function _settleFull(side: int): void {
        if (root._pendingFull !== side)
            return;
        const image = side === 0 ? backFullA : backFullB;
        if (image.status !== Image.Ready)
            return;
        root._fullFront = side;
        root._pendingFull = -1;
    }

    onShownChanged: {
        if (root.shown) {
            root.presetEditorOpen = false;
            root.closing = false;
            root._pendingEditorPath = "";
            root.wheelAccum = 0;
            root.hoveredCardKey = "";
            root._groupMemory = ({});
            root.snapshot = Object.assign({}, WallpaperService.wallpapers);
            root._snapshotPresetPath = WallpaperService.matchingPresetEntry()?.path ?? "";
            root._snapshotTargetPath = root.activeTargetPath;
            WallpaperService.browsing = true;
            WallpaperService.error = "";
            root.mode = WallpaperService.enabledPresets.length > 0 ? "presets" : (root.media.length > 0 ? "images" : "presets");
            root.reveal = 0;
            root._revealDuration = 420;
            root.syncSelectionFromCurrent();
            if (root.mode === "images")
                root.applyNow();
            root._updateBackdrop();
            Qt.callLater(() => {
                if (root.shown && !root.closing) {
                    root.reveal = 1;
                    carousel.forceActiveFocus();
                }
            });
        } else {
            applyTimer.stop();
            closeTimer.stop();
            root.closing = false;
            root.presetEditorOpen = false;
            root.reveal = 0;
            root.hoveredCardKey = "";
            root.snapshot = ({});
            root._snapshotPresetPath = "";
            root._snapshotTargetPath = "";
            root._backPath = "";
            root._backAUrl = "";
            root._backBUrl = "";
            root._fullAUrl = "";
            root._fullBUrl = "";
            root._front = -1;
            root._pendingFront = -1;
            root._fullFront = -1;
            root._pendingFull = -1;
            root._hasBack = false;
            WallpaperService.browsing = false;
        }
    }

    property Connections _presetsWatcher: Connections {
        target: WallpaperService

        function onPresetsChanged() {
            Qt.callLater(() => root._handlePresetsChanged());
        }
    }

    onMediaChanged: {
        if (!root.shown || root.presetEditorOpen)
            return;
        if (root.mode === "images") {
            const selectedPath = root.selectedEntry?.path ?? "";
            if (selectedPath !== "") {
                const index = root.media.findIndex(e => e.path === selectedPath);
                if (index >= 0) {
                    root.goToIndex(index, false);
                    return;
                }
            }
            root.syncSelectionFromCurrent();
        }
    }

    onPreviewTargetPathChanged: root._updateBackdrop()

    Behavior on scroll {
        enabled: root.animateScroll
        NumberAnimation {
            duration: root.transitionMs
            easing.type: Easing.OutCubic
        }
    }

    Behavior on reveal {
        NumberAnimation {
            duration: root._revealDuration
            easing.type: root.closing ? Easing.InCubic : Easing.OutCubic
        }
    }

    Timer {
        id: applyTimer
        interval: 350
        onTriggered: root.applyNow()
    }

    Timer {
        id: closeTimer
        interval: 240
        onTriggered: {
            root.closing = false;
            root.closed();
        }
    }

    // Live wallpaper behind the deck, lightly dimmed
    Item {
        id: backdrop

        anchors.fill: parent
        visible: root.shown
        opacity: root.shown && !root.closing ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: 220
                easing.type: Easing.OutCubic
            }
        }

        Rectangle {
            anchors.fill: parent
            color: "#000000"
        }

        Image {
            id: backA

            anchors.fill: parent
            source: root._backAUrl
            sourceSize: Qt.size(root.decodeDim, root.decodeDim)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            smooth: true
            opacity: root._hasBack && root._front === 0 && backA.status === Image.Ready ? 1 : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: 280
                    easing.type: Easing.OutCubic
                }
            }

            onStatusChanged: root._settlePreview(0)
        }

        Image {
            id: backB

            anchors.fill: parent
            source: root._backBUrl
            sourceSize: Qt.size(root.decodeDim, root.decodeDim)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            smooth: true
            opacity: root._hasBack && root._front === 1 && backB.status === Image.Ready ? 1 : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: 280
                    easing.type: Easing.OutCubic
                }
            }

            onStatusChanged: root._settlePreview(1)
        }

        Image {
            id: backFullA

            anchors.fill: parent
            source: root._fullAUrl
            sourceSize: Qt.size(root.decodeDim, root.decodeDim)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            smooth: true
            opacity: root._hasBack && root._fullFront === 0 && backFullA.status === Image.Ready ? 1 : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: 320
                    easing.type: Easing.OutCubic
                }
            }

            onStatusChanged: root._settleFull(0)
        }

        Image {
            id: backFullB

            anchors.fill: parent
            source: root._fullBUrl
            sourceSize: Qt.size(root.decodeDim, root.decodeDim)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            smooth: true
            opacity: root._hasBack && root._fullFront === 1 && backFullB.status === Image.Ready ? 1 : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: 320
                    easing.type: Easing.OutCubic
                }
            }

            onStatusChanged: root._settleFull(1)
        }

        Rectangle {
            anchors.fill: parent
            color: "#000000"
            opacity: 0.28
        }
    }

    // Top overlay so the wheel works over the deck and chrome without blocking hover or clicks
    MouseArea {
        anchors.fill: parent
        z: 10001
        visible: root.shown && !root.presetEditorOpen && !root.closing
        acceptedButtons: Qt.NoButton
        onWheel: wheel => {
            if (root.closing || root.presetEditorOpen)
                return;
            let delta = wheel.angleDelta.y;
            if (delta === 0)
                delta = wheel.pixelDelta.y * 4;
            root.wheelAccum += delta;
            while (Math.abs(root.wheelAccum) >= 120) {
                const dir = root.wheelAccum > 0 ? -1 : 1;
                root.wheelAccum -= Math.sign(root.wheelAccum) * 120;
                root.step(dir);
            }
            wheel.accepted = true;
        }
    }

    Item {
        id: carousel

        anchors.fill: parent
        visible: !root.presetEditorOpen
        focus: true
        activeFocusOnTab: true

        Keys.onLeftPressed: root.step(-1)
        Keys.onRightPressed: root.step(1)
        Keys.onUpPressed: {
            if (root.mode === "presets" && root.hasGroups)
                root.switchGroup(-1);
            else
                root.step(-1);
        }
        Keys.onDownPressed: {
            if (root.mode === "presets" && root.hasGroups)
                root.switchGroup(1);
            else
                root.step(1);
        }
        Keys.onReturnPressed: event => {
            const all = root.mode === "images" && (event.modifiers & Qt.ControlModifier) !== 0;
            root.commitSelected(all);
        }
        Keys.onEnterPressed: event => {
            const all = root.mode === "images" && (event.modifiers & Qt.ControlModifier) !== 0;
            root.commitSelected(all);
        }
        Keys.onSpacePressed: event => {
            const all = root.mode === "images" && (event.modifiers & Qt.ControlModifier) !== 0;
            root.commitSelected(all);
        }

        Repeater {
            id: cardRepeater

            model: root.cardModels

            delegate: Item {
                id: card

                required property var modelData
                required property int index

                readonly property var entry: modelData.entry
                readonly property int entryIndex: modelData.entryIndex
                readonly property string cardKey: modelData.key
                readonly property real d: modelData.virtualized
                    ? entryIndex + modelData.copy * root.itemCount - root.scrollMod
                    : root.slotDistance(entryIndex)
                readonly property real ad: Math.abs(d)
                readonly property bool selected: root.itemCount > 0 && ad < 0.5
                readonly property bool inView: ad <= root.edgeEnd + 0.01
                readonly property real t: Math.max(0, Math.min(1, ad))
                readonly property real bodyWidth: root.sliceBody + (root.selectedBody - root.sliceBody) * (1 - t)
                readonly property real centerOffset: ad <= 1
                    ? ad * root.firstStep
                    : root.firstStep + (ad - 1) * root.sliceStep
                readonly property real stagger: Math.min(ad, 6) * 0.05
                readonly property real localReveal: root.easeOut(Math.max(0, Math.min(1, (root.reveal - stagger) / 0.55)))
                readonly property real edge: ad <= root.edgeStart ? 1
                    : Math.max(0, 1 - (ad - root.edgeStart) / Math.max(0.001, root.edgeEnd - root.edgeStart))
                readonly property string cardPath: root.pathForEntry(entry)
                readonly property bool missingFile: cardPath !== "" && WallpaperService.isMissing(cardPath)
                readonly property bool noWallpaper: cardPath === ""
                readonly property bool isImage: !entry.preset
                readonly property bool isCurrent: root.mode === "presets"
                    ? (root._snapshotPresetPath !== "" && entry.path === root._snapshotPresetPath)
                    : (root._snapshotTargetPath !== "" && WallpaperService.expandPath(entry.path) === root._snapshotTargetPath)
                readonly property bool hasMissing: entry.preset && (entry.missing?.length ?? 0) > 0
                readonly property bool hovered: root.hoveredCardKey === card.cardKey && deckMouse.containsMouse && !selected
                readonly property real badgeSafe: 12
                readonly property real badgeBottom: 10
                readonly property real badgeTop: 10
                readonly property real badgeHeight: 16

                function containsPoint(px: real, py: real): bool {
                    const sy = py - y;
                    if (sy < 0 || sy > root.cardHeight)
                        return false;
                    const left = root.skew * (1 - sy / root.cardHeight);
                    const lx = px - x - left;
                    return lx >= 0 && lx <= bodyWidth;
                }

                visible: inView && root.itemCount > 0
                width: bodyWidth + root.skew
                height: root.cardHeight
                x: root.width / 2 + Math.sign(d) * centerOffset * localReveal - width / 2
                y: root.deckTop
                z: 1000 - Math.round(ad * 100)
                opacity: edge

                Item {
                    id: cardContent

                    x: 0
                    y: 0
                    width: card.width
                    height: card.height

                    Rectangle {
                        anchors.fill: parent
                        color: Theme.adapt("#141414")
                    }

                    Image {
                        anchors.fill: parent
                        source: card.cardPath === "" || card.missingFile ? "" : WallpaperService.previewUrl(card.cardPath)
                        sourceSize: Qt.size(root.decodeDim, root.decodeDim)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: true
                        smooth: true
                        visible: status === Image.Ready
                    }

                    Rectangle {
                        anchors.fill: parent
                        color: "#000000"
                        opacity: card.selected ? 0 : (card.hovered ? 0.10 : 0.25)
                    }

                    Text {
                        anchors.centerIn: parent
                        width: Math.max(0, parent.width - 32)
                        visible: card.noWallpaper || card.missingFile
                        text: card.missingFile
                            ? "Image missing"
                            : (root.targetMonitor === "" ? "No display" : "No wallpaper for " + root.targetMonitor)
                        color: card.missingFile ? Theme.adapt("#e06c6c") : Theme.textDim
                        font.pixelSize: 11
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                    }
                }

                ShaderEffectSource {
                    id: cardSource

                    sourceItem: cardContent
                    sourceRect: Qt.rect(0, 0, card.width, card.height)
                    hideSource: true
                    live: true
                    smooth: true
                }

                ShaderEffect {
                    x: -root.cardPad
                    y: -root.cardPad
                    width: card.width + root.cardPad * 2
                    height: card.height + root.cardPad * 2
                    fragmentShader: "shaders/slanted-card.frag.qsb"

                    property variant source: cardSource
                    property size effectSize: Qt.size(width, height)
                    property real pad: root.cardPad
                    property real bodyWidth: card.bodyWidth
                    property real cardHeight: card.height
                    property real skew: root.skew
                    property real cornerRadius: root.cornerRadius
                    property real outlineWidth: card.selected ? 2 : (card.hovered ? 1 : 0)
                    property color outlineColor: Theme.text
                    property real outlineOpacity: card.selected ? 0.95 : (card.hovered ? 0.55 : 0)
                    property real shadowStrength: card.selected ? 0 : 0.45
                }

                Rectangle {
                    visible: card.isCurrent
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: card.badgeBottom
                    x: (card.badgeBottom + card.badgeHeight) * root.skewRatio + card.badgeSafe
                    width: currentLabel.implicitWidth + 12
                    height: card.badgeHeight
                    radius: 3
                    color: Theme.panel
                    opacity: 0.86
                    border.width: 1
                    border.color: Theme.border

                    Text {
                        id: currentLabel

                        anchors.centerIn: parent
                        text: "current"
                        color: Theme.text
                        font.pixelSize: 9
                        font.weight: Font.Medium
                    }
                }

                Rectangle {
                    visible: card.isImage
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: card.badgeBottom
                    x: card.bodyWidth + card.badgeBottom * root.skewRatio - card.badgeSafe - width
                    width: 28
                    height: card.badgeHeight
                    radius: 3
                    color: Theme.panel
                    opacity: 0.86
                    border.width: 1
                    border.color: Theme.border

                    Text {
                        anchors.centerIn: parent
                        text: "PIC"
                        color: Theme.textDim
                        font.pixelSize: 8
                        font.weight: Font.Medium
                    }
                }

                Rectangle {
                    visible: card.hasMissing
                    anchors.top: parent.top
                    anchors.topMargin: card.badgeTop
                    x: card.bodyWidth + root.skew - (card.badgeTop + card.badgeHeight) * root.skewRatio - card.badgeSafe - width
                    width: 16
                    height: card.badgeHeight
                    radius: 8
                    color: Theme.panel
                    opacity: 0.92
                    border.width: 1
                    border.color: Theme.border

                    Text {
                        anchors.centerIn: parent
                        text: "!"
                        color: Theme.adapt("#e06c6c")
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }
                }
            }
        }

        MouseArea {
            id: deckMouse

            anchors.fill: parent
            z: 10000
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            cursorShape: root.hoveredCardKey !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor

            onPositionChanged: mouse => root._updateHover(mouse.x, mouse.y)
            onExited: root.hoveredCardKey = ""
            onClicked: mouse => {
                const item = root._cardAt(mouse.x, mouse.y);
                if (!item)
                    return;
                carousel.forceActiveFocus();
                const ctrl = (mouse.modifiers & Qt.ControlModifier) !== 0;
                if (root.mode === "images" && ctrl) {
                    WallpaperService.applyToAll(item.entry.path);
                    root.startCloseAnimation();
                    return;
                }
                if (item.selected) {
                    root.commitSelected(false);
                } else {
                    root.goToIndex(item.entryIndex, true);
                    root.queueApply();
                }
            }
            onDoubleClicked: mouse => {
                if (root._cardAt(mouse.x, mouse.y))
                    root.commitSelected(false);
            }
        }
    }

    Text {
        parent: root
        anchors.centerIn: parent
        visible: root.shown && !root.presetEditorOpen && root.itemCount === 0
        text: root.mode === "presets"
            ? "No presets yet — press New to create one"
            : "No images in the library yet"
        color: Theme.textDim
        font.pixelSize: 13
        z: 60
    }

    Item {
        id: chipBar

        z: 60
        visible: root.shown && !root.presetEditorOpen
        x: Math.max(24, Math.min(root.width / 2 - root.selectedBody / 2 + root.skew / 2, root.width - width - 24))
        y: root.deckTop - height - 8
        width: chipRow.implicitWidth
        height: 26
        opacity: root.closing ? 0 : 1

        Behavior on opacity {
            NumberAnimation {
                duration: 180
            }
        }

        MouseArea {
            anchors.fill: parent
        }

        Row {
            id: chipRow

            height: parent.height
            spacing: 6 - root.chipSkew

            SlantedChip {
                anchors.verticalCenter: parent.verticalCenter
                text: "Presets"
                minWidth: 86
                active: root.mode === "presets"
                skew: root.chipSkew
                onClicked: root.setMode("presets")
            }

            SlantedChip {
                anchors.verticalCenter: parent.verticalCenter
                text: "Images"
                minWidth: 86
                active: root.mode === "images"
                skew: root.chipSkew
                onClicked: root.setMode("images")
            }

            SlantedChip {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.mode === "presets" && (root.hasGroups || root.currentGroup !== "")
                text: root.groupLabel(root.currentGroup)
                    + (root.hasGroups ? " · " + (root.groupIndex + 1) + "/" + root.presetGroups.length : "")
                active: true
                interactive: root.hasGroups
                skew: root.chipSkew
                maxWidth: 200
                onClicked: root.switchGroup(1)
            }

            SlantedChip {
                anchors.verticalCenter: parent.verticalCenter
                text: root.selectedEntry?.title || root.selectedEntry?.name
                    || (root.mode === "presets" ? "No presets" : "No images")
                active: true
                interactive: false
                skew: root.chipSkew
                maxWidth: 220
            }

            SlantedChip {
                anchors.verticalCenter: parent.verticalCenter
                text: (root.itemCount === 0 ? 0 : root.selectedIndex + 1) + " / " + root.itemCount
                interactive: false
                skew: root.chipSkew
            }

            SlantedChip {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.mode === "presets"
                text: "Edit"
                skew: root.chipSkew
                enabled: root.selectedEntry?.preset === true
                onClicked: root.openPresetEditor(root.selectedEntry)
            }

            SlantedChip {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.mode === "presets"
                text: "New"
                skew: root.chipSkew
                onClicked: root.openPresetEditor(null)
            }

            SlantedChip {
                anchors.verticalCenter: parent.verticalCenter
                text: "Shuffle"
                minWidth: 86
                skew: root.chipSkew
                enabled: root.itemCount > 0
                onClicked: root.shuffle()
            }
        }
    }

    readonly property real chipSkew: 26 * root.skewRatio

    onScrollChanged: {
        if (root.shown && !root.presetEditorOpen && deckMouse.containsMouse)
            root._updateHover(deckMouse.mouseX, deckMouse.mouseY);
    }

    MonitorStrip {
        id: monitorStrip

        z: 55
        visible: root.shown && !root.presetEditorOpen && root.itemCount > 0
        x: root.width / 2 - width / 2
        y: root.deckTop + root.cardHeight + 18
        items: root.monitorItems
        slabHeight: Math.round(Math.max(30, Math.min(46, root.height * 0.042)))
        skewPercent: root.skewRatio * 100
        opacity: root.closing ? 0 : 1

        Behavior on opacity {
            NumberAnimation {
                duration: 180
            }
        }
    }

    Rectangle {
        id: hint

        z: 55
        visible: root.shown && !root.presetEditorOpen && root.itemCount > 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: monitorStrip.y + monitorStrip.height + 12
        width: hintLabel.implicitWidth + 18
        height: 22
        radius: 4
        color: Theme.panel
        opacity: 0.86
        border.width: 1
        border.color: Theme.border

        MouseArea {
            anchors.fill: parent
        }

        Text {
            id: hintLabel

            anchors.centerIn: parent
            text: root.mode === "presets"
                ? (root.hasGroups
                    ? "← → browse · ↑ ↓ group · Enter or Esc apply"
                    : "← → browse · Enter or Esc apply")
                : "← → browse · Enter or Esc apply · Ctrl+Enter all monitors"
            color: Theme.text
            font.pixelSize: 11
        }
    }

    Text {
        z: 55
        visible: WallpaperService.error !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 30
        text: WallpaperService.error
        color: Theme.adapt("#e06c6c")
        font.pixelSize: 12
    }

    PresetEditor {
        id: presetEditor

        opened: root.presetEditorOpen
        targetScreen: root.targetScreenObj
        screens: root.screenList
        onClosed: (path, group) => root.onEditorClosed(path, group)
    }
}
