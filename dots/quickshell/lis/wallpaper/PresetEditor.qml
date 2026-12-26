import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs.common
import qs.settings

// Preset editor: presets on the left, name and monitor layout in the middle, library on the right
Scope {
    id: root

    property bool opened: false
    property var targetScreen: null
    property var screens: []
    property var editing: null
    property var wallpapers: ({})
    property string selectedMonitor: ""
    property bool deleteArmed: false

    property string _status: ""
    property string _savedSig: ""
    property string _saveSig: ""
    property bool _saving: false
    property var _afterSave: null
    property string _saveKind: "edit"
    property var _dupMap: ({})
    property bool _enabled: true
    property bool _initialEnabled: true
    property string _initialGroup: ""
    property string _dupGroup: ""
    property bool _applyImported: true
    property bool _pickerFolder: false
    property string _initialName: ""
    property var _initialWallpapers: ({})
    property bool _createdInSession: false
    property bool _importing: false
    property string _pendingImportMonitor: ""
    property bool _pickerStarting: false
    property string _dragSource: ""
    property string _dragOver: ""
    property point _dragPos: Qt.point(0, 0)

    readonly property bool isNew: root.editing === null
    readonly property bool picking: picker.running || root._pickerStarting || root._importing
    readonly property string selectedPath: root.pathForScreenName(root.selectedMonitor)
    readonly property var missingScreens: root.screens.filter(s => root.pathForScreenName(s.name) === "")
    readonly property var missingFileScreens: root.screens.filter(s => {
        const path = root.pathForScreenName(s.name);
        return path !== "" && WallpaperService.isMissing(path);
    })
    readonly property var presetRows: {
        const rows = [];
        let foundSelected = false;
        if (root.isNew) {
            const title = nameInput.text.trim();
            rows.push({
                path: "",
                title: title === "" ? "Untitled preset" : title,
                untitled: title === "",
                group: groupInput.text.trim(),
                enabled: root._enabled,
                wallpapers: root.wallpapers
            });
        }
        for (const entry of WallpaperService.presets) {
            const selected = !root.isNew && entry.path === (root.editing?.path ?? "");
            if (selected)
                foundSelected = true;
            rows.push({
                path: entry.path,
                title: selected ? (nameInput.text.trim() || entry.title) : entry.title,
                untitled: false,
                group: selected ? groupInput.text.trim() : (entry.group ?? ""),
                enabled: selected ? root._enabled : entry.enabled !== false,
                wallpapers: selected ? root.wallpapers : (entry.wallpapers ?? {})
            });
        }
        if (!root.isNew && root.editing && !foundSelected) {
            rows.push({
                path: root.editing.path,
                title: nameInput.text.trim() || root.editing.title || "",
                untitled: false,
                group: groupInput.text.trim(),
                enabled: root._enabled,
                wallpapers: root.wallpapers
            });
        }
        return rows;
    }
    readonly property var knownGroups: {
        const out = [];
        for (const entry of WallpaperService.presets) {
            const name = (entry.group ?? "").trim();
            if (name !== "" && !out.includes(name))
                out.push(name);
        }
        return out;
    }

    signal closed(string path, string group)

    function screenFor(name: string): var {
        return root.screens.find(s => s.name === name) ?? null;
    }

    function keyFor(name: string): string {
        const screen = root.screenFor(name);
        return screen ? screen.id : WallpaperService.monitorId(name);
    }

    function pathForScreenName(name: string): string {
        const screen = root.screenFor(name);
        if (!screen)
            return "";
        return root.wallpapers[screen.id] ?? "";
    }

    function orientationFor(name: string): string {
        const screen = root.screenFor(name);
        return screen?.orientation ?? "landscape";
    }

    function _isCurrentMachineKey(key: string): bool {
        for (const s of root.screens) {
            if (key === s.id || key === "conn:" + s.name || key === s.name || key === "orient:" + s.orientation)
                return true;
        }
        return false;
    }

    function _buildWallpapers(entry: var): var {
        const map = {};
        if (entry) {
            const source = entry.wallpapers ?? {};
            for (const key of Object.keys(source)) {
                if (!root._isCurrentMachineKey(key) && typeof source[key] === "string" && source[key] !== "")
                    map[key] = source[key];
            }
            for (const s of root.screens) {
                const resolved = WallpaperService.resolveWallpaper(source, s);
                if (resolved !== "")
                    map[s.id] = resolved;
            }
        } else {
            for (const s of root.screens) {
                const current = WallpaperService.wallpaperFor(s.name);
                if (current !== "")
                    map[s.id] = current;
            }
        }
        return map;
    }

    function _cleanMap(): var {
        const out = {};
        for (const key of Object.keys(root.wallpapers)) {
            const value = root.wallpapers[key];
            if (typeof value === "string" && value !== "")
                out[key] = WallpaperService.expandPath(value);
        }
        return out;
    }

    function _cleanGroup(): string {
        return groupInput.text.trim();
    }

    function _sig(name: string, map: var, enabled: bool, group: string): string {
        const clean = (name ?? "").trim();
        const groupName = (group ?? "").trim();
        const keys = Object.keys(map ?? {}).filter(k => typeof map[k] === "string" && map[k] !== "").sort();
        return clean + "|" + (enabled ? "on" : "off") + "|" + groupName + "|" + keys.map(k => k + "=" + map[k]).join("|");
    }

    readonly property bool dirty: root._sig(nameInput.text, root.wallpapers, root._enabled, groupInput.text) !== root._sig(root._initialName, root._initialWallpapers, root._initialEnabled, root._initialGroup)
    readonly property bool _unsaved: root._sig(nameInput.text, root.wallpapers, root._enabled, groupInput.text) !== root._savedSig

    readonly property string statusText: {
        if (root._status !== "")
            return root._status;
        if (WallpaperService.error !== "")
            return WallpaperService.error;
        if (root.missingScreens.length > 0) {
            const names = root.missingScreens.map(s => s.name);
            if (names.length === 1)
                return names[0] + " has no wallpaper";
            return names.slice(0, -1).join(", ") + " and " + names[names.length - 1] + " have no wallpaper";
        }
        if (root.missingFileScreens.length > 0) {
            const names = root.missingFileScreens.map(s => s.name);
            return names.join(", ") + (names.length === 1 ? " has a missing image" : " have missing images");
        }
        return "Changes save automatically · Ctrl+Z to revert";
    }
    readonly property bool statusIsError: root._status !== "" || WallpaperService.error !== ""

    function loadEntry(entry: var, pickFocused: bool, defaultGroup: var): void {
        root._saving = false;
        root._afterSave = null;
        root._saveKind = "edit";
        root._dupMap = ({});
        root._dupGroup = "";
        root._status = "";
        root.deleteArmed = false;
        disarm.stop();
        root._importing = false;
        root._pendingImportMonitor = "";
        root._dragSource = "";
        root._dragOver = "";
        root._createdInSession = false;
        root.editing = entry ?? null;
        root._enabled = entry?.enabled !== false;
        root._initialEnabled = root._enabled;
        nameInput.text = entry ? (entry.title ?? "") : "";
        groupInput.text = entry ? (entry.group ?? "") : (defaultGroup ?? "");
        root.wallpapers = root._buildWallpapers(entry);
        root._initialName = nameInput.text;
        root._initialGroup = groupInput.text.trim();
        root._initialWallpapers = Object.assign({}, root.wallpapers);
        root._savedSig = root._sig(nameInput.text, root.wallpapers, root._enabled, groupInput.text);
        if (pickFocused || !root.screens.some(s => s.name === root.selectedMonitor)) {
            const targetName = root.targetScreen?.name ?? "";
            const focused = Hyprland.focusedMonitor?.name ?? "";
            if (root.screens.some(s => s.name === targetName))
                root.selectedMonitor = targetName;
            else if (root.screens.some(s => s.name === focused))
                root.selectedMonitor = focused;
            else
                root.selectedMonitor = root.screens[0]?.name ?? "";
        }
    }

    function open(entry: var, defaultGroup: var): void {
        root.loadEntry(entry, true, defaultGroup ?? "");
        Qt.callLater(() => {
            if (root.opened && !root.picking) {
                nameInput.forceActiveFocus();
                nameInput.cursorPosition = nameInput.text.length;
            }
        });
    }

    function _nameError(name: string): string {
        const clean = (name ?? "").trim();
        if (clean === "")
            return "Name it to save";
        const lower = clean.toLowerCase();
        for (const entry of WallpaperService.presets) {
            if (entry.path === (root.editing?.path ?? ""))
                continue;
            if ((entry.title ?? "").trim().toLowerCase() === lower)
                return "Another preset is called " + clean;
        }
        return "";
    }

    function _startSave(after: var): void {
        const name = nameInput.text.trim();
        const map = root._cleanMap();
        root._saveKind = "edit";
        root._saving = true;
        root._afterSave = after ?? null;
        root._saveSig = root._sig(name, map, root._enabled, groupInput.text);
        root._status = "";
        WallpaperService.savePresetSilent(name, map, root.editing?.path ?? "", root._enabled, groupInput.text);
    }

    function setGroup(name: string): void {
        groupInput.text = name;
        root._status = "";
        if (!root.opened || root.picking)
            return;
        if (root.isNew && nameInput.text.trim() === "")
            return;
        root._autosave();
    }

    function toggleEnabled(): void {
        root._enabled = !root._enabled;
        root._status = "";
        if (!root.isNew)
            root._autosave();
    }

    function _trySave(after: var): bool {
        if (!root.opened)
            return false;
        const name = nameInput.text.trim();
        const err = root._nameError(name);
        if (err !== "") {
            root._status = err;
            return false;
        }
        if (!root._unsaved) {
            root._status = "";
            if (typeof after === "function")
                after();
            return true;
        }
        if (root._saving) {
            if (typeof after === "function")
                root._afterSave = after;
            return true;
        }
        root._startSave(after);
        return true;
    }

    function _autosave(): void {
        if (!root.opened || root._saving)
            return;
        const name = nameInput.text.trim();
        const err = root._nameError(name);
        if (err !== "") {
            root._status = err;
            return;
        }
        if (!root._unsaved) {
            root._status = "";
            return;
        }
        root._startSave(null);
    }

    function _finishClose(path: string): void {
        root._afterSave = null;
        root._saveKind = "edit";
        root.closed(path, root._cleanGroup());
    }

    function requestClose(): void {
        if (!root.opened || root.picking)
            return;
        const name = nameInput.text.trim();
        if (root.editing === null && name === "") {
            if (root.dirty) {
                root._status = "Name it to save";
                return;
            }
            root._finishClose("");
            return;
        }
        if (!root._trySave(() => root._finishClose(root.editing?.path ?? "")))
            return;
    }

    function revert(): void {
        if (!root.opened)
            return;
        nameInput.text = root._initialName;
        groupInput.text = root._initialGroup;
        root.wallpapers = Object.assign({}, root._initialWallpapers);
        root._enabled = root._initialEnabled;
        root._status = "";
        root._dragSource = "";
        root._dragOver = "";
        if (root.editing !== null && root._createdInSession) {
            WallpaperService.deletePreset(root.editing.path);
            root.editing = null;
            root._createdInSession = false;
            root._saving = false;
            root._afterSave = null;
            root._saveKind = "edit";
            root._savedSig = root._sig(root._initialName, root.wallpapers, root._initialEnabled, root._initialGroup);
            return;
        }
        if (root._saving)
            return;
        if (root._unsaved)
            root._startSave(null);
    }

    function selectPreset(entry: var): void {
        if (!root.isNew && entry.path === (root.editing?.path ?? ""))
            return;
        if (root.isNew && entry.path === "")
            return;
        if (root.editing === null && nameInput.text.trim() === "" && !root.dirty) {
            root.loadEntry(entry, false);
            return;
        }
        const target = entry;
        root._trySave(() => root.loadEntry(target, false));
    }

    function newPreset(): void {
        if (root.editing === null && nameInput.text.trim() === "" && !root.dirty) {
            nameInput.forceActiveFocus();
            return;
        }
        const group = root._cleanGroup();
        const go = () => {
            root.loadEntry(null, false, group);
            Qt.callLater(() => nameInput.forceActiveFocus());
        };
        root._trySave(go);
    }

    function movePreset(path: string, delta: int): void {
        const paths = WallpaperService.presets.map(e => e.path);
        const index = paths.indexOf(path);
        const target = index + delta;
        if (index < 0 || target < 0 || target >= paths.length)
            return;
        const next = paths.slice();
        next.splice(index, 1);
        next.splice(target, 0, path);
        WallpaperService.reorderPresets(next);
    }

    function setWallpaperFor(monitor: string, path: string): void {
        if (monitor === "")
            return;
        const key = root.keyFor(monitor);
        const map = Object.assign({}, root.wallpapers);
        if (path === "")
            delete map[key];
        else
            map[key] = WallpaperService.expandPath(path);
        root.wallpapers = map;
        root._autosave();
    }

    function swapWallpapers(a: string, b: string): void {
        if (a === "" || b === "" || a === b)
            return;
        const ka = root.keyFor(a);
        const kb = root.keyFor(b);
        const map = Object.assign({}, root.wallpapers);
        const pa = map[ka] ?? "";
        const pb = map[kb] ?? "";
        if (pb === "")
            delete map[ka];
        else
            map[ka] = pb;
        if (pa === "")
            delete map[kb];
        else
            map[kb] = pa;
        root.wallpapers = map;
        root._autosave();
    }

    function sameOnAllMonitors(): void {
        const source = root.pathForScreenName(root.selectedMonitor);
        if (source === "")
            return;
        const map = Object.assign({}, root.wallpapers);
        for (const s of root.screens)
            map[s.id] = source;
        root.wallpapers = map;
        root._autosave();
    }

    function _uniqueCopyName(base: string): string {
        const taken = new Set(WallpaperService.presets.map(e => (e.title ?? "").trim().toLowerCase()));
        let name = base + " copy";
        let n = 2;
        while (taken.has(name.toLowerCase())) {
            name = base + " copy " + n;
            n++;
        }
        return name;
    }

    function duplicatePreset(): void {
        if (root._saving || root.picking || !root.editing?.path)
            return;
        const proceed = () => {
            const base = root.editing?.title ?? nameInput.text.trim();
            const copyName = root._uniqueCopyName(base);
            const map = root._cleanMap();
            root._saveKind = "duplicate";
            root._dupMap = map;
            root._dupGroup = root._cleanGroup();
            root._saving = true;
            root._afterSave = null;
            root._saveSig = root._sig(copyName, map, root._enabled, groupInput.text);
            root._status = "";
            WallpaperService.savePresetSilent(copyName, map, "", root._enabled, groupInput.text);
        };
        root._trySave(proceed);
    }

    function remove(): void {
        if (!root.editing?.path || root.picking || root._saving)
            return;
        if (!root.deleteArmed) {
            root.deleteArmed = true;
            disarm.restart();
            return;
        }
        root.deleteArmed = false;
        disarm.stop();
        const deletedPath = root.editing.path;
        const presets = WallpaperService.presets;
        const index = presets.findIndex(e => e.path === deletedPath);
        const remaining = presets.filter(e => e.path !== deletedPath);
        const next = remaining.length > 0 ? remaining[Math.min(Math.max(index, 0), remaining.length - 1)] : null;
        WallpaperService.deletePreset(deletedPath);
        root.loadEntry(next, false);
    }

    function removeImage(path: string): void {
        if (path === "" || root.picking)
            return;
        const clean = WallpaperService.expandPath(path);
        const used = Object.values(root.wallpapers).some(p =>
            typeof p === "string" && WallpaperService.expandPath(p) === clean);
        if (used) {
            root._status = "Image is in use by this preset";
            return;
        }
        root._status = "";
        WallpaperService.removeMedia([path]);
    }

    function chooseFor(monitor: string): void {
        if (monitor === "" || root.picking)
            return;
        root.selectedMonitor = monitor;
        libraryGrid.focusFirst();
    }

    function pickFiles(): void {
        if (root.picking)
            return;
        root._pickerFolder = false;
        root._pendingImportMonitor = root.selectedMonitor;
        root._pickerStarting = true;
        picker.command = ["python3", Quickshell.shellPath("scripts/pick-image.py"), "Choose wallpapers", "wallpaper"];
        picker.running = true;
    }

    function pickFolder(): void {
        if (root.picking)
            return;
        root._pickerFolder = true;
        root._pendingImportMonitor = "";
        root._pickerStarting = true;
        picker.command = ["python3", Quickshell.shellPath("scripts/pick-image.py"), "Import a folder of wallpapers", "folder"];
        picker.running = true;
    }

    function importPaths(paths: var, apply: bool): void {
        if (!paths || paths.length === 0)
            return;
        root._importing = true;
        root._applyImported = apply;
        if (apply && root._pendingImportMonitor === "")
            root._pendingImportMonitor = root.selectedMonitor;
        WallpaperService.addMedia(paths);
    }

    function decodePaths(urls: var): var {
        const out = [];
        if (!urls)
            return out;
        for (let i = 0; i < urls.length; i++) {
            let s = String(urls[i]);
            if (s.indexOf("file://") === 0) {
                s = s.replace(/^file:\/\/localhost/, "").replace(/^file:\/\//, "");
                try {
                    s = decodeURIComponent(s);
                } catch (e) {}
            }
            if (s !== "")
                out.push(s);
        }
        return out;
    }

    function screenAtCanvas(p: point): string {
        const b = canvas.bounds;
        const f = canvas.factor;
        const vx = (p.x - canvas.offsetX) / f + b.x;
        const vy = (p.y - canvas.offsetY) / f + b.y;
        for (const s of root.screens) {
            if (vx >= s.x && vx < s.x + s.width && vy >= s.y && vy < s.y + s.height)
                return s.name;
        }
        return "";
    }

    Timer {
        id: disarm

        interval: 3000
        onTriggered: root.deleteArmed = false
    }

    Connections {
        target: WallpaperService

        function onPresetSaved(oldPath, newPath, savedName) {
            if (!root.opened || !root._saving)
                return;
            root._saving = false;
            const after = root._afterSave;
            root._afterSave = null;
            if (root._saveKind === "duplicate") {
                root._saveKind = "edit";
                const entry = {
                    path: newPath,
                    title: savedName,
                    group: root._dupGroup,
                    preset: true,
                    enabled: root._enabled,
                    wallpapers: Object.assign({}, root._dupMap)
                };
                root.loadEntry(entry, false, root._dupGroup);
                root._createdInSession = true;
                if (typeof after === "function")
                    after();
                return;
            }
            const wasNew = root.editing === null;
            const sameTarget = root.editing === null || root.editing.path === oldPath;
            if (sameTarget) {
                root.editing = {
                    path: newPath,
                    title: savedName,
                    group: root._cleanGroup(),
                    preset: true,
                    enabled: root._enabled,
                    wallpapers: root._cleanMap()
                };
                if (wasNew)
                    root._createdInSession = true;
            }
            root._savedSig = root._saveSig;
            if (root._unsaved) {
                root._startSave(after);
                return;
            }
            root._status = "";
            if (typeof after === "function")
                after();
        }

        function onPresetSaveFailed(name, code, message) {
            if (!root.opened || !root._saving)
                return;
            root._saving = false;
            root._afterSave = null;
            root._saveKind = "edit";
            root._status = message;
        }

        function onMediaAdded(paths) {
            if (!root._importing)
                return;
            root._importing = false;
            const monitor = root._pendingImportMonitor;
            const apply = root._applyImported;
            root._pendingImportMonitor = "";
            root._applyImported = true;
            if (!root.opened)
                return;
            if (!paths || paths.length === 0) {
                if (!apply)
                    root._status = "No images in that folder";
                return;
            }
            if (apply && monitor !== "") {
                root.setWallpaperFor(monitor, paths[0]);
                Qt.callLater(() => {
                    if (root.opened && !root.picking)
                        libraryGrid.focusFirst();
                });
            }
        }
    }

    Process {
        id: picker

        command: ["python3", Quickshell.shellPath("scripts/pick-image.py"), "Choose wallpapers", "wallpaper"]

        stdout: StdioCollector {
            id: pickerOut
        }
        stderr: StdioCollector {
            id: pickerErr
        }

        onExited: code => {
            root._pickerStarting = false;
            if (code === 0) {
                const paths = pickerOut.text.split("\n").map(s => s.trim()).filter(s => s !== "");
                if (paths.length > 0) {
                    if (root._pickerFolder)
                        root.importPaths([paths[0]], false);
                    else
                        root.importPaths(paths, true);
                }
                root._pickerFolder = false;
            } else if (code === 1) {
                root._pickerFolder = false;
                root._status = "";
            } else {
                root._pickerFolder = false;
                console.warn("[wallpaper] file chooser failed:", pickerErr.text.trim());
                root._status = "Couldn't open the file chooser";
            }
            Qt.callLater(() => {
                if (root.opened && !root.picking && !root._importing)
                    root.chooseFor(root.selectedMonitor);
            });
        }
    }

    PanelWindow {
        id: win

        screen: root.targetScreen
        visible: root.opened && !root.picking
        color: "transparent"

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: keyboard.mode
        WlrLayershell.exclusiveZone: -1
        WlrLayershell.namespace: "quickshell"

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        PanelKeyboard {
            id: keyboard

            open: root.opened && !root.picking
            initialFocus: nameInput
        }

        Shortcut {
            sequences: ["Escape"]
            enabled: root.opened && !root.picking
            onActivated: root.requestClose()
        }

        Shortcut {
            sequences: ["Ctrl+Z"]
            enabled: root.opened && !root.picking && root.dirty
            onActivated: root.revert()
        }

        Shortcut {
            sequences: ["PgUp"]
            enabled: root.opened && !root.picking
            onActivated: libraryGrid.scrollPage(-1)
        }

        Shortcut {
            sequences: ["PgDown"]
            enabled: root.opened && !root.picking
            onActivated: libraryGrid.scrollPage(1)
        }

        MouseArea {
            anchors.fill: parent
            enabled: root.opened && !root.picking
            onClicked: root.requestClose()
        }

        Item {
            id: panelWrap

            anchors.centerIn: parent
            width: Math.min(1340, win.width - 80)
            height: Math.min(880, win.height - 60)

            MouseArea {
                anchors.fill: parent
            }

            PanelFrame {
                anchors.fill: parent
                title: root.isNew ? "New preset" : "Edit preset"
                subtitle: "Changes save automatically"
                showBackdrop: false
                onCloseRequested: root.requestClose()

                RowLayout {
                    anchors.fill: parent
                    anchors.topMargin: 8
                    anchors.leftMargin: 24
                    anchors.rightMargin: 24
                    anchors.bottomMargin: 24
                    spacing: 20

                    ColumnLayout {
                        Layout.preferredWidth: 240
                        Layout.fillWidth: false
                        Layout.fillHeight: true
                        spacing: 10

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 36
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                text: "Presets"
                                color: Theme.textDim
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                leftPadding: 4
                            }

                            PanelButton {
                                implicitHeight: 28
                                text: "New preset"
                                onClicked: root.newPreset()
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 1
                            color: Theme.fill("#262626")
                        }

                        Flickable {
                            id: presetsFlick

                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            contentWidth: width
                            contentHeight: presetsColumn.height
                            boundsBehavior: Flickable.StopAtBounds
                            flickableDirection: Flickable.VerticalFlick

                            Column {
                                id: presetsColumn

                                width: presetsFlick.width
                                spacing: 2

                                move: Transition {
                                    NumberAnimation { properties: "y"; duration: 150; easing.type: Easing.OutCubic }
                                }

                                Repeater {
                                    id: presetsRepeater

                                    model: ScriptModel {
                                        values: presetsReorder.arrange(root.presetRows)
                                        objectProp: "path"
                                    }

                                    delegate: Item {
                                        id: presetWrap

                                        required property var modelData
                                        required property int index

                                        readonly property bool isDragged: presetsReorder.key === presetWrap.modelData.path

                                        width: presetsColumn.width
                                        height: presetRow.height
                                        z: presetWrap.isDragged ? 10 : 0

                                        Rectangle {
                                            id: presetRow

                                            readonly property bool isSelected: presetWrap.modelData.path === (root.isNew ? "" : (root.editing?.path ?? ""))
                                            readonly property var rowWallpapers: presetWrap.modelData.wallpapers ?? ({})
                                            readonly property var rowPaths: root.screens.map(s => WallpaperService.resolveWallpaper(presetRow.rowWallpapers, s))
                                            readonly property bool hasAny: presetRow.rowPaths.some(p => p !== "")

                                            width: parent.width
                                            height: 64
                                            y: presetWrap.isDragged ? presetsReorder.top - presetWrap.y : 0
                                            radius: 8
                                            color: presetRow.isSelected
                                                ? (presetRow.activeFocus ? Theme.adapt("#262626") : Theme.border)
                                                : rowArea.containsMouse || presetRow.activeFocus ? Theme.hover : "transparent"

                                            activeFocusOnTab: true
                                            readonly property string listRow: "presets"
                                            Keys.onUpPressed: event => {
                                                if (event.modifiers & Qt.ShiftModifier)
                                                    root.movePreset(presetWrap.modelData.path, -1);
                                                else
                                                    KeyNav.step(presetRow, false);
                                            }
                                            Keys.onDownPressed: event => {
                                                if (event.modifiers & Qt.ShiftModifier)
                                                    root.movePreset(presetWrap.modelData.path, 1);
                                                else
                                                    KeyNav.step(presetRow, true);
                                            }
                                            Keys.onSpacePressed: root.selectPreset(presetWrap.modelData)
                                            Keys.onReturnPressed: root.selectPreset(presetWrap.modelData)
                                            Keys.onEnterPressed: root.selectPreset(presetWrap.modelData)

                                            ColumnLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 24
                                                anchors.rightMargin: 10
                                                spacing: 4

                                                Item { Layout.fillHeight: true }

                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 6

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: presetWrap.modelData.title
                                                        textFormat: Text.PlainText
                                                        elide: Text.ElideRight
                                                        color: presetWrap.modelData.enabled === false
                                                            ? Theme.adapt("#6b6b6b")
                                                            : (presetWrap.modelData.untitled ? Theme.adapt("#808080") : Theme.text)
                                                        font.pixelSize: 13
                                                        font.weight: Font.Medium
                                                    }

                                                    Text {
                                                        visible: (presetWrap.modelData.group ?? "") !== ""
                                                        text: presetWrap.modelData.group ?? ""
                                                        color: Theme.textDim
                                                        font.pixelSize: 10
                                                        elide: Text.ElideRight
                                                        Layout.maximumWidth: 70
                                                    }

                                                    Text {
                                                        visible: presetWrap.modelData.enabled === false
                                                        text: "Disabled"
                                                        color: Theme.textDim
                                                        font.pixelSize: 10
                                                    }
                                                }

                                                Row {
                                                    Layout.fillWidth: true
                                                    spacing: 3
                                                    visible: presetRow.hasAny

                                                    Repeater {
                                                        model: root.screens

                                                        delegate: Item {
                                                            required property var modelData
                                                            readonly property string path: WallpaperService.resolveWallpaper(presetRow.rowWallpapers, modelData)
                                                            readonly property bool missing: path !== "" && WallpaperService.isMissing(path)
                                                            readonly property real aspect: (modelData.width > 0 && modelData.height > 0)
                                                                ? modelData.width / modelData.height : 16 / 9

                                                            width: Math.max(10, Math.min(32, Math.round(20 * aspect)))
                                                            height: 20

                                                            ClippingRectangle {
                                                                anchors.fill: parent
                                                                radius: 3
                                                                color: Theme.fill("#1b1b1b")
                                                                border.width: 1
                                                                border.color: missing ? Theme.adapt("#e06c6c") : Theme.border

                                                                Image {
                                                                    anchors.fill: parent
                                                                    source: path === "" || missing ? "" : WallpaperService.previewUrl(path)
                                                                    sourceSize: Qt.size(180, 180)
                                                                    fillMode: Image.PreserveAspectCrop
                                                                    asynchronous: true
                                                                    cache: true
                                                                }
                                                            }
                                                        }
                                                    }
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    visible: !presetRow.hasAny
                                                    text: "No wallpapers"
                                                    color: Theme.textDim
                                                    font.pixelSize: 11
                                                }

                                                Item { Layout.fillHeight: true }
                                            }

                                            MouseArea {
                                                id: rowArea

                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    presetRow.forceActiveFocus();
                                                    root.selectPreset(presetWrap.modelData);
                                                }
                                            }

                                            Item {
                                                visible: presetWrap.modelData.path !== ""
                                                anchors.left: parent.left
                                                anchors.leftMargin: 4
                                                anchors.top: parent.top
                                                anchors.bottom: parent.bottom
                                                width: 18

                                                Column {
                                                    anchors.centerIn: parent
                                                    spacing: 3

                                                    Repeater {
                                                        model: 3

                                                        Row {
                                                            spacing: 3

                                                            Rectangle { width: 3; height: 3; radius: 1.5; color: Theme.adapt("#444444") }
                                                            Rectangle { width: 3; height: 3; radius: 1.5; color: Theme.adapt("#444444") }
                                                        }
                                                    }
                                                }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.SizeVerCursor
                                                    preventStealing: true
                                                    onPressed: mouse => {
                                                        const rows = root.presetRows;
                                                        const ids = rows.map(r => r.path);
                                                        const first = root.isNew ? 1 : 0;
                                                        presetsReorder.start(ids, presetWrap.modelData.path,
                                                            mapToItem(presetsColumn, mouse.x, mouse.y).y, first, ids.length - 1);
                                                    }
                                                    onPositionChanged: mouse => {
                                                        if (pressed)
                                                            presetsReorder.move(mapToItem(presetsColumn, mouse.x, mouse.y).y);
                                                    }
                                                    onReleased: presetsReorder.end()
                                                    onCanceled: presetsReorder.end()
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Reorder {
                            id: presetsReorder

                            column: presetsColumn
                            repeater: presetsRepeater
                            keyProp: "path"
                            onDropped: ids => WallpaperService.reorderPresets(ids.filter(p => p !== ""))
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.fillHeight: true
                        Layout.topMargin: 36
                        color: Theme.fill("#262626")
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 10

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 40
                            radius: 6
                            color: Theme.fill("#131313")
                            border.width: 1
                            border.color: nameInput.activeFocus ? Theme.text : Theme.border

                            TextInput {
                                id: nameInput

                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                verticalAlignment: TextInput.AlignVCenter
                                activeFocusOnTab: true
                                color: Theme.text
                                selectionColor: Theme.fill("#333333")
                                selectedTextColor: Theme.adapt("#ffffff")
                                font.pixelSize: 18
                                font.weight: Font.DemiBold
                                clip: true
                                selectByMouse: true
                                onTextChanged: if (root._status !== "") root._status = ""
                                onAccepted: if (root.opened) root._trySave(null)
                                onEditingFinished: if (root.opened && !root.picking) root._trySave(null)
                                Keys.onPressed: event => {
                                    if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_Z) {
                                        root.revert();
                                        event.accepted = true;
                                    }
                                }

                                Text {
                                    visible: nameInput.text.length === 0
                                    text: "Preset name"
                                    color: Theme.adapt("#4a4a4a")
                                    font: nameInput.font
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: "Group"
                                color: Theme.textDim
                                font.pixelSize: 12
                                Layout.preferredWidth: 42
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 32
                                radius: 6
                                color: Theme.fill("#131313")
                                border.width: 1
                                border.color: groupInput.activeFocus ? Theme.text : Theme.border

                                TextInput {
                                    id: groupInput

                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    verticalAlignment: TextInput.AlignVCenter
                                    activeFocusOnTab: true
                                    color: Theme.text
                                    selectionColor: Theme.fill("#333333")
                                    selectedTextColor: Theme.adapt("#ffffff")
                                    font.pixelSize: 12
                                    clip: true
                                    selectByMouse: true
                                    onTextChanged: if (root._status !== "") root._status = ""
                                    onAccepted: if (root.opened) root._trySave(null)
                                    onEditingFinished: if (root.opened && !root.picking) root._trySave(null)
                                    Keys.onPressed: event => {
                                        if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_Z) {
                                            root.revert();
                                            event.accepted = true;
                                        }
                                    }

                                    Text {
                                        visible: groupInput.text.length === 0
                                        text: "No group"
                                        color: Theme.adapt("#4a4a4a")
                                        font: groupInput.font
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                    }
                                }
                            }
                        }

                        Flow {
                            Layout.fillWidth: true
                            spacing: 12
                            visible: root.knownGroups.length > 0 || groupInput.text.trim() !== ""

                            ActionText {
                                text: "No group"
                                visible: groupInput.text.trim() !== ""
                                onActivated: root.setGroup("")
                            }

                            Repeater {
                                model: root.knownGroups

                                delegate: ActionText {
                                    required property string modelData
                                    text: modelData
                                    enabled: groupInput.text.trim() !== modelData
                                    onActivated: root.setGroup(modelData)
                                }
                            }
                        }

                        Flow {
                            Layout.fillWidth: true
                            spacing: 14

                            ActionText {
                                text: "Revert"
                                visible: root.dirty
                                onActivated: root.revert()
                            }

                            ActionText {
                                text: "Duplicate"
                                visible: !root.isNew && (root.editing?.path ?? "") !== ""
                                onActivated: root.duplicatePreset()
                            }

                            ActionText {
                                text: "Use on all monitors"
                                visible: root.selectedPath !== ""
                                onActivated: root.sameOnAllMonitors()
                            }

                            ActionText {
                                text: root._enabled ? "Disable preset" : "Enable preset"
                                visible: !root.isNew
                                onActivated: root.toggleEnabled()
                            }

                            ActionText {
                                text: root.deleteArmed ? "Click again to delete" : "Delete preset"
                                danger: true
                                visible: !root.isNew
                                onActivated: root.remove()
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 1
                            color: Theme.fill("#262626")
                        }

                        Rectangle {
                            id: canvas

                            readonly property var bounds: {
                                let minX = Infinity;
                                let minY = Infinity;
                                let maxX = -Infinity;
                                let maxY = -Infinity;
                                for (const s of root.screens) {
                                    minX = Math.min(minX, s.x);
                                    minY = Math.min(minY, s.y);
                                    maxX = Math.max(maxX, s.x + s.width);
                                    maxY = Math.max(maxY, s.y + s.height);
                                }
                                if (minX === Infinity)
                                    return { x: 0, y: 0, w: 1920, h: 1080 };
                                return { x: minX, y: minY, w: maxX - minX, h: maxY - minY };
                            }
                            readonly property real factor: Math.min((width - 40) / Math.max(1, bounds.w), (height - 40) / Math.max(1, bounds.h))
                            readonly property real offsetX: (width - bounds.w * factor) / 2
                            readonly property real offsetY: (height - bounds.h * factor) / 2

                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumHeight: 180
                            radius: 8
                            color: Theme.fill("#131313")
                            clip: true

                            Repeater {
                                model: root.screens

                                delegate: ClippingRectangle {
                                    id: tile

                                    required property var modelData
                                    readonly property string screenKey: root.keyFor(tile.modelData.name)
                                    readonly property string path: root.wallpapers[tile.screenKey] ?? ""
                                    readonly property bool isSelected: tile.modelData.name === root.selectedMonitor
                                    readonly property bool missing: tile.path !== "" && WallpaperService.isMissing(tile.path)
                                    readonly property bool hot: tileArea.containsMouse || tile.activeFocus
                                    readonly property bool dropTarget: root._dragSource !== "" && root._dragOver === tile.modelData.name && root._dragSource !== tile.modelData.name

                                    x: canvas.offsetX + (tile.modelData.x - canvas.bounds.x) * canvas.factor
                                    y: canvas.offsetY + (tile.modelData.y - canvas.bounds.y) * canvas.factor
                                    width: tile.modelData.width * canvas.factor
                                    height: tile.modelData.height * canvas.factor
                                    radius: 6
                                    color: Theme.fill("#1c1c1c")
                                    border.width: tile.isSelected || tile.hot || tile.dropTarget || tile.missing ? 2 : 1
                                    border.color: tile.missing
                                        ? Theme.adapt("#e06c6c")
                                        : (tile.isSelected || tile.hot || tile.dropTarget ? Theme.text : Theme.fill("#2e2e2e"))

                                    activeFocusOnTab: true
                                    readonly property string listRow: "monitors"
                                    Keys.onLeftPressed: KeyNav.step(tile, false)
                                    Keys.onUpPressed: KeyNav.step(tile, false)
                                    Keys.onRightPressed: KeyNav.step(tile, true)
                                    Keys.onDownPressed: KeyNav.step(tile, true)
                                    Keys.onReturnPressed: root.chooseFor(tile.modelData.name)
                                    Keys.onEnterPressed: root.chooseFor(tile.modelData.name)
                                    Keys.onSpacePressed: root.chooseFor(tile.modelData.name)
                                    onActiveFocusChanged: if (activeFocus) root.selectedMonitor = tile.modelData.name

                                    Image {
                                        anchors.fill: parent
                                        source: tile.path === "" || tile.missing ? "" : WallpaperService.previewUrl(tile.path)
                                        sourceSize: Qt.size(960, 960)
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        cache: true
                                        smooth: true
                                        visible: status === Image.Ready
                                    }

                                    Rectangle {
                                        anchors.fill: parent
                                        color: "#000000"
                                        opacity: tile.missing ? 0.35 : 0
                                    }

                                    Rectangle {
                                        anchors.fill: parent
                                        visible: tile.missing
                                        color: Theme.adapt("#e06c6c")
                                        opacity: 0.22
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        width: Math.max(0, parent.width - 24)
                                        visible: tile.path === "" || tile.missing
                                        text: tile.missing ? "Missing image" : "No wallpaper"
                                        color: tile.missing ? Theme.adapt("#e06c6c") : Theme.textDim
                                        font.pixelSize: 11
                                        horizontalAlignment: Text.AlignHCenter
                                        wrapMode: Text.WordWrap
                                    }

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        anchors.margins: 6
                                        height: 18
                                        radius: 4
                                        color: Theme.panel
                                        opacity: 0.82

                                        Text {
                                            anchors.fill: parent
                                            anchors.leftMargin: 5
                                            anchors.rightMargin: 5
                                            verticalAlignment: Text.AlignVCenter
                                            text: tile.modelData.name + " · " + tile.modelData.width + "×" + tile.modelData.height
                                            color: Theme.text
                                            font.pixelSize: 10
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                            horizontalAlignment: Text.AlignHCenter
                                        }
                                    }

                                    MouseArea {
                                        id: tileArea

                                        property bool dragging: false
                                        property point startPos

                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        preventStealing: true
                                        onClicked: {
                                            tile.forceActiveFocus();
                                            root.selectedMonitor = tile.modelData.name;
                                        }
                                        onDoubleClicked: root.chooseFor(tile.modelData.name)
                                        onPressed: mouse => {
                                            tile.forceActiveFocus();
                                            root.selectedMonitor = tile.modelData.name;
                                            dragging = false;
                                            startPos = mapToItem(canvas, mouse.x, mouse.y);
                                        }
                                        onPositionChanged: mouse => {
                                            if (!pressed)
                                                return;
                                            const p = mapToItem(canvas, mouse.x, mouse.y);
                                            if (!dragging && Math.hypot(p.x - startPos.x, p.y - startPos.y) > 8) {
                                                dragging = true;
                                                root._dragSource = tile.modelData.name;
                                            }
                                            if (dragging) {
                                                root._dragPos = p;
                                                root._dragOver = root.screenAtCanvas(p);
                                            }
                                        }
                                        onReleased: mouse => {
                                            if (dragging) {
                                                const p = mapToItem(canvas, mouse.x, mouse.y);
                                                const target = root.screenAtCanvas(p);
                                                if (target !== "" && target !== root._dragSource)
                                                    root.swapWallpapers(root._dragSource, target);
                                            }
                                            dragging = false;
                                            root._dragSource = "";
                                            root._dragOver = "";
                                        }
                                        onCanceled: {
                                            dragging = false;
                                            root._dragSource = "";
                                            root._dragOver = "";
                                        }
                                    }

                                    DropArea {
                                        anchors.fill: parent
                                        onDropped: drop => {
                                            const paths = root.decodePaths(drop.urls);
                                            if (paths.length > 0) {
                                                drop.acceptProposedAction();
                                                root._pendingImportMonitor = tile.modelData.name;
                                                root.importPaths(paths, true);
                                            }
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                visible: root._dragSource !== ""
                                x: root._dragPos.x - width / 2
                                y: root._dragPos.y - height / 2
                                width: 54
                                height: 34
                                radius: 4
                                color: Theme.panel
                                opacity: 0.85
                                border.width: 1
                                border.color: Theme.text
                                z: 50

                                Text {
                                    anchors.centerIn: parent
                                    text: root._dragSource
                                    color: Theme.text
                                    font.pixelSize: 10
                                    font.weight: Font.Medium
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                text: root.statusText
                                color: root.statusIsError ? Theme.adapt("#e06c6c") : Theme.textDim
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }

                            PanelButton {
                                text: "Change wallpaper…"
                                enabled: !root.picking && root.selectedMonitor !== ""
                                onClicked: root.chooseFor(root.selectedMonitor)
                            }
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.fillHeight: true
                        Layout.topMargin: 36
                        color: Theme.fill("#262626")
                    }

                    LibraryGrid {
                        id: libraryGrid

                        Layout.preferredWidth: 324
                        Layout.fillHeight: true
                        media: WallpaperService.media
                        selectedPath: root.pathForScreenName(root.selectedMonitor)
                        preferredOrientation: root.orientationFor(root.selectedMonitor)
                        onChosen: path => root.setWallpaperFor(root.selectedMonitor, path)
                        onFilesDropped: paths => {
                            root._pendingImportMonitor = root.selectedMonitor;
                            root.importPaths(paths, true);
                        }
                        onImportRequested: root.pickFiles()
                        onFolderImportRequested: root.pickFolder()
                        onRemoveRequested: path => root.removeImage(path)
                    }
                }
            }
        }
    }
}
