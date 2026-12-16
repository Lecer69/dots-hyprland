pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: root

    property real spacing: 20
    property real _contentW: 0
    property real _contentH: 0
    property bool _pending: false
    readonly property var categories: [...CheatsheetService.keybindCategories, ""]

    onWidthChanged: root._schedule()
    onHeightChanged: root._schedule()

    // Packs categories top-to-bottom into columns; a taller target fits more in each column
    function _pack(sizes: var, targetH: real, gap: real): var {
        const placements = [];
        let x = 0, y = 0, colW = 0, totalW = 0, totalH = 0;
        for (let i = 0; i < sizes.length; i++) {
            const s = sizes[i];
            if (y > 0 && y + s.h > targetH) {
                totalW = Math.max(totalW, x + colW);
                totalH = Math.max(totalH, y - gap);
                x += colW + gap;
                y = 0;
                colW = 0;
            }
            placements.push({ x: x, y: y });
            y += s.h + gap;
            colW = Math.max(colW, s.w);
        }
        if (sizes.length > 0) {
            totalW = Math.max(totalW, x + colW);
            totalH = Math.max(totalH, Math.max(0, y - gap));
        }
        return { placements: placements, width: totalW, height: totalH };
    }

    function _schedule(): void {
        if (root._pending)
            return;
        root._pending = true;
        Qt.callLater(root._relayout);
    }

    function _relayout(): void {
        root._pending = false;
        const items = [];
        const sizes = [];
        for (let i = 0; i < repeater.count; i++) {
            const item = repeater.itemAt(i);
            if (!item || !item.visible)
                continue;
            const w = item.implicitWidth;
            const h = item.implicitHeight;
            if (!(w > 0 && h > 0))
                continue;
            items.push(item);
            sizes.push({ w: w, h: h });
        }
        if (items.length === 0) {
            root._contentW = Math.max(1, root.width);
            root._contentH = Math.max(1, root.height);
            return;
        }

        const gap = root.spacing;
        const maxItemW = sizes.reduce((a, s) => Math.max(a, s.w), 0);
        const totalH = sizes.reduce((a, s) => a + s.h, 0) + gap * (sizes.length - 1);
        const viewW = Math.max(1, root.width);
        const viewH = Math.max(1, root.height);

        let target = viewH;
        if (root._pack(sizes, target, gap).width > viewW) {
            if (maxItemW > viewW) {
                target = Math.max(1, totalH);
            } else {
                let lo = target;
                let hi = Math.max(target, totalH);
                for (let i = 0; i < 24; i++) {
                    const mid = (lo + hi) / 2;
                    if (root._pack(sizes, mid, gap).width <= viewW)
                        hi = mid;
                    else
                        lo = mid;
                }
                target = hi;
            }
        }

        const layout = root._pack(sizes, target, gap);
        const offsetX = Math.max(0, Math.floor((viewW - layout.width) / 2));
        for (let i = 0; i < items.length; i++) {
            items[i].x = Math.round(offsetX + layout.placements[i].x);
            items[i].y = Math.round(layout.placements[i].y);
        }
        root._contentW = Math.max(viewW, layout.width);
        root._contentH = Math.max(viewH, layout.height);
    }

    Flickable {
        id: flick

        anchors.fill: parent
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        contentWidth: Math.max(width, root._contentW)
        contentHeight: Math.max(height, root._contentH)
        interactive: contentHeight > height || contentWidth > width

        Item {
            id: stage

            width: flick.contentWidth
            height: flick.contentHeight

            Repeater {
                id: repeater

                model: root.categories

                delegate: CheatsheetCategory {
                    required property var modelData

                    categoryName: modelData

                    Component.onCompleted: root._schedule()
                    onImplicitWidthChanged: root._schedule()
                    onImplicitHeightChanged: root._schedule()
                    onVisibleChanged: root._schedule()
                }
            }
        }
    }
}
