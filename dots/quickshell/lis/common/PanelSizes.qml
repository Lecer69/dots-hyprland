pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Sizes panels were resized to, by name; positions are never kept
Singleton {
    id: root

    property var sizes: ({})

    function get(name: string): var {
        const s = root.sizes[name];
        return s && s.width > 0 && s.height > 0 ? Qt.size(s.width, s.height) : null;
    }

    // null forgets it
    function set(name: string, size: var): void {
        const next = Object.assign({}, root.sizes);
        if (size)
            next[name] = { width: Math.round(size.width), height: Math.round(size.height) };
        else
            delete next[name];
        if (JSON.stringify(next) === JSON.stringify(root.sizes))
            return;
        root.sizes = next;
        file.setText(JSON.stringify(next, null, 2) + "\n");
    }

    FileView {
        id: file

        path: Quickshell.env("HOME") + "/.config/lis/panel-sizes.json"
        printErrors: false
    }

    Component.onCompleted: {
        file.waitForJob();
        try {
            root.sizes = JSON.parse(file.text() || "{}") ?? {};
        } catch (e) {
            root.sizes = {};
        }
    }
}
