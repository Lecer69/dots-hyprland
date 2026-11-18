import QtQuick

// Under a panel: the empty part of its header moves it, its edges resize it. It always opens centered;
// a size is kept for the next open unless it's under 2/3 of the normal size or over 90% of the screen.
Item {
    id: root

    property Item panel: null
    property bool open: false
    // What its size is kept under
    property string name: ""

    property bool moved: false
    property point offset: Qt.point(0, 0)
    // Shown at `size` instead of its normal size
    property bool sized: false
    property size size: Qt.size(0, 0)
    property size natural: Qt.size(0, 0)
    // Resized since it opened, so a screen change leaves it
    property bool changed: false

    readonly property int outside: 8
    readonly property int inside: 3
    readonly property int margin: 8
    readonly property int step: 40

    function keepable(s: size): bool {
        return s.width >= root.natural.width * 2 / 3 && s.height >= root.natural.height * 2 / 3
            && s.width <= root.width * 0.9 && s.height <= root.height * 0.9;
    }

    function keep(): void {
        PanelSizes.set(root.name, root.sized && root.keepable(root.size) ? root.size : null);
    }

    // After the window and the panel have their sizes
    function restore(): void {
        if (!root.open || !root.panel || root.sized || root.changed || root.width <= 0 || root.height <= 0)
            return;
        if (root.panel.width <= 0 || root.panel.height <= 0)
            return;
        root.natural = Qt.size(root.panel.width, root.panel.height);
        const kept = PanelSizes.get(root.name);
        if (kept && root.keepable(kept)) {
            root.size = kept;
            root.sized = true;
        }
    }

    // A screen the kept size doesn't fit shows the normal size
    function refit(): void {
        if (root.open && root.sized && !root.changed && !root.keepable(root.size))
            root.sized = false;
        Qt.callLater(root.restore);
    }

    onWidthChanged: root.refit()
    onHeightChanged: root.refit()

    onOpenChanged: {
        if (root.open) {
            Qt.callLater(root.restore);
            return;
        }
        root.moved = false;
        root.offset = Qt.point(0, 0);
        root.sized = false;
        root.changed = false;
    }

    // Centered at the normal size, which is kept too
    function reset(): void {
        root.moved = false;
        root.offset = Qt.point(0, 0);
        root.sized = false;
        root.changed = true;
        root.keep();
    }

    // Kept on the screen
    function move(x: real, y: real): void {
        const maxX = Math.max(0, (root.width - root.panel.width) / 2 - root.margin);
        const maxY = Math.max(0, (root.height - root.panel.height) / 2 - root.margin);
        root.offset = Qt.point(Math.max(-maxX, Math.min(maxX, x)), Math.max(-maxY, Math.min(maxY, y)));
        root.moved = true;
    }

    function setSize(w: real, h: real): void {
        if (!root.sized)
            root.natural = Qt.size(root.panel.width, root.panel.height);
        root.size = Qt.size(Math.max(280, Math.min(root.width - 2 * root.margin, w)), Math.max(160, Math.min(root.height - 2 * root.margin, h)));
        root.sized = true;
        root.changed = true;
    }

    // h and v: -1 for the left or top edge, 1 for the right or bottom, 0 for neither; the opposite edges stay
    function resize(h: int, v: int, from: size, at: point, dx: real, dy: real): void {
        root.setSize(from.width + h * dx, from.height + v * dy);
        root.move(at.x + h * (root.size.width - from.width) / 2, at.y + v * (root.size.height - from.height) / 2);
    }

    function nudge(dx: int, dy: int): void {
        const at = root.moved ? root.offset : Qt.point(0, 0);
        root.move(at.x + dx * root.step, at.y + dy * root.step);
    }

    function grow(dw: int, dh: int): void {
        root.setSize(root.panel.width + dw * root.step, root.panel.height + dh * root.step);
        root.nudge(0, 0);
        root.keep();
    }

    Binding {
        target: root.panel
        property: "width"
        value: root.size.width
        when: root.sized
    }

    Binding {
        target: root.panel
        property: "height"
        value: root.size.height
        when: root.sized
    }

    Binding {
        target: root.panel
        property: "anchors.horizontalCenterOffset"
        value: root.offset.x
        when: root.moved
    }

    Binding {
        target: root.panel
        property: "anchors.verticalCenterOffset"
        value: root.offset.y
        when: root.moved
    }

    Shortcut { sequences: ["Alt+Left"]; enabled: root.open; onActivated: root.nudge(-1, 0) }
    Shortcut { sequences: ["Alt+Right"]; enabled: root.open; onActivated: root.nudge(1, 0) }
    Shortcut { sequences: ["Alt+Up"]; enabled: root.open; onActivated: root.nudge(0, -1) }
    Shortcut { sequences: ["Alt+Down"]; enabled: root.open; onActivated: root.nudge(0, 1) }
    Shortcut { sequences: ["Alt+Shift+Left"]; enabled: root.open; onActivated: root.grow(-1, 0) }
    Shortcut { sequences: ["Alt+Shift+Right"]; enabled: root.open; onActivated: root.grow(1, 0) }
    Shortcut { sequences: ["Alt+Shift+Up"]; enabled: root.open; onActivated: root.grow(0, -1) }
    Shortcut { sequences: ["Alt+Shift+Down"]; enabled: root.open; onActivated: root.grow(0, 1) }
    Shortcut { sequences: ["Alt+0"]; enabled: root.open; onActivated: root.reset() }

    MouseArea {
        property point start
        property point at

        visible: root.panel !== null
        x: root.panel ? root.panel.x + root.inside : 0
        y: root.panel ? root.panel.y + root.inside : 0
        width: root.panel ? root.panel.width - 2 * root.inside : 0
        height: 56 - root.inside
        preventStealing: true
        onPressed: mouse => {
            start = mapToItem(root, mouse.x, mouse.y);
            at = root.moved ? root.offset : Qt.point(0, 0);
        }
        onPositionChanged: mouse => {
            const p = mapToItem(root, mouse.x, mouse.y);
            root.move(at.x + p.x - start.x, at.y + p.y - start.y);
        }
        onDoubleClicked: root.reset()
    }

    Repeater {
        // Edges, then corners on top
        model: [[-1, 0], [1, 0], [0, -1], [0, 1], [-1, -1], [1, 1], [1, -1], [-1, 1]]

        delegate: MouseArea {
            id: grip

            required property var modelData
            readonly property int h: modelData[0]
            readonly property int v: modelData[1]
            readonly property int thickness: root.outside + root.inside
            property point start
            property point at
            property size from

            visible: root.panel !== null
            x: !root.panel ? 0 : grip.h < 0 ? root.panel.x - root.outside : grip.h > 0 ? root.panel.x + root.panel.width - root.inside : root.panel.x + root.inside
            y: !root.panel ? 0 : grip.v < 0 ? root.panel.y - root.outside : grip.v > 0 ? root.panel.y + root.panel.height - root.inside : root.panel.y + root.inside
            width: grip.h === 0 && root.panel ? root.panel.width - 2 * root.inside : grip.thickness
            height: grip.v === 0 && root.panel ? root.panel.height - 2 * root.inside : grip.thickness
            preventStealing: true
            cursorShape: grip.h === 0 ? Qt.SizeVerCursor : grip.v === 0 ? Qt.SizeHorCursor
                : grip.h === grip.v ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor
            onPressed: mouse => {
                start = mapToItem(root, mouse.x, mouse.y);
                at = root.moved ? root.offset : Qt.point(0, 0);
                from = Qt.size(root.panel.width, root.panel.height);
            }
            onPositionChanged: mouse => {
                const p = mapToItem(root, mouse.x, mouse.y);
                root.resize(grip.h, grip.v, from, at, p.x - start.x, p.y - start.y);
            }
            onReleased: root.keep()
        }
    }
}
