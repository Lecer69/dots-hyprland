import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.common

Scope {
    id: root

    function open(): void {
        host.open();
    }

    function close(): void {
        host.close();
    }

    function toggle(): void {
        host.toggle();
    }

    PanelHost {
        id: host

        name: "wallpaper"
        description: "Toggles the wallpaper selector"
        namespace: "quickshell:wallpaper"
        closeOnClickOutside: true
        ownsIpc: true
        // While the file chooser or preset editor is open
        hidden: (host.item?.picking ?? false) || (host.item?.presetEditorOpen ?? false)

        property var targetScreen: null
        screen: host.targetScreen

        function focusedScreen(): var {
            return Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0] ?? null;
        }

        toggle: () => {
            if (host.item?.picking || host.item?.closing) return;
            if (host.shown) {
                host.close();
                return;
            }
            host.targetScreen = host.focusedScreen();
            host.shown = true;
        }
        open: () => {
            if (host.item?.picking || host.item?.closing) return;
            host.targetScreen = host.focusedScreen();
            host.shown = true;
        }
        close: () => {
            if (!host.item) {
                host.shown = false;
                return;
            }
            if (host.item.presetEditorOpen) {
                host.item.closeEditor();
                return;
            }
            if (host.item.closing)
                return;
            if (host.item.shown)
                host.item.commitSelected(false);
            else
                host.shown = false;
        }

        WallpaperPanel {
            anchors.fill: parent
            shown: host.panelShown
            screenName: host.targetScreen?.name ?? ""
            onClosed: host.shown = false
        }

        property IpcHandler ipc: IpcHandler {
            target: "wallpaper"

            function toggle(): void {
                host.toggle();
            }
            function open(): void {
                host.open();
            }
            function close(): void {
                host.close();
            }
            function next(): string {
                return WallpaperService.nextPreset(1);
            }
            function prev(): string {
                return WallpaperService.nextPreset(-1);
            }
            function random(): string {
                return WallpaperService.randomPreset(true);
            }
            function apply(name: string): string {
                return WallpaperService.applyByName(name);
            }
            function list(): string {
                return JSON.stringify(WallpaperService.presets.map(e => ({
                    title: e.title,
                    name: e.name,
                    group: e.group ?? "",
                    missing: (e.missing ?? []).length > 0
                })));
            }
        }

        property GlobalShortcut shortcutNext: GlobalShortcut {
            name: "wallpaperNext"
            description: "Next wallpaper preset"
            onPressed: WallpaperService.nextPreset(1)
        }

        property GlobalShortcut shortcutPrev: GlobalShortcut {
            name: "wallpaperPrev"
            description: "Previous wallpaper preset"
            onPressed: WallpaperService.nextPreset(-1)
        }

        property GlobalShortcut shortcutRandom: GlobalShortcut {
            name: "wallpaperRandom"
            description: "Random wallpaper preset"
            onPressed: WallpaperService.randomPreset(true)
        }
    }

    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: previewWindow

            required property ShellScreen modelData

            readonly property bool isTarget: host.targetScreen !== null
                && modelData.name === host.targetScreen.name
            readonly property string previewPath: {
                const panel = host.item;
                if (!panel || !host.panelShown || host.hidden)
                    return "";
                return panel.previewPathFor(modelData);
            }

            screen: modelData
            visible: host.panelShown && !host.hidden && !previewWindow.isTarget
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.exclusiveZone: -1
            WlrLayershell.namespace: "quickshell:wallpaper"

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Item {
                anchors.fill: parent
                opacity: host.item && host.item.shown && !host.item.closing
                    && host.panelShown && !host.hidden ? 1 : 0

                Behavior on opacity {
                    NumberAnimation {
                        duration: 220
                        easing.type: Easing.OutCubic
                    }
                }

                WallpaperPreviewPane {
                    anchors.fill: parent
                    path: previewWindow.previewPath
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.close()
            }
        }
    }
}
