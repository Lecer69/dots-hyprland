pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.common
import qs.music
import qs.settings.data
import qs.settings.components

// A Spotify link resolves its tracks and downloads each from a YouTube upload
// with the same title and length, or the artist's own SoundCloud upload
ColumnLayout {
    id: root

    property bool linkMode: false
    property string status: ""

    readonly property string format: SettingsData.s.music?.downloadFormat ?? "best"

    signal addRequested(string url, string format)

    readonly property var jobs: {
        const list = [];
        for (const key in MusicService.jobs)
            list.push(MusicService.jobs[key]);
        return list.sort((a, b) => b.id - a.id);
    }
    readonly property var active: root.jobs.filter(j => ["queued", "resolving", "downloading", "tagging"].includes(j.state))

    // The model only changes when a job appears or goes away; progress and
    // messages are read from MusicService.jobs inside each delegate.
    ListModel {
        id: jobModel
    }

    function syncJobs(): void {
        const ids = root.jobs.map(job => String(job.id));
        for (let i = jobModel.count - 1; i >= 0; --i) {
            if (!ids.includes(jobModel.get(i).jobId))
                jobModel.remove(i);
        }
        for (let i = 0; i < ids.length; ++i) {
            let at = -1;
            for (let j = 0; j < jobModel.count; ++j) {
                if (jobModel.get(j).jobId === ids[i]) {
                    at = j;
                    break;
                }
            }
            if (at === -1)
                jobModel.insert(i, { jobId: ids[i] });
            else if (at !== i)
                jobModel.move(at, i, 1);
        }
    }

    Component.onCompleted: root.syncJobs()

    Connections {
        target: MusicService

        function onJobsChanged() {
            root.syncJobs();
        }
    }

    spacing: 12

    RowLayout {
        Layout.fillWidth: true
        spacing: 12

        Text {
            text: "Add Music"
            color: Theme.adapt("#ffffff")
            font.pixelSize: 20
            font.weight: Font.DemiBold
        }

        Text {
            Layout.fillWidth: true
            text: MusicService.downloadDir
            elide: Text.ElideMiddle
            color: Theme.textDim
            font.pixelSize: 12
        }

        PanelButton {
            text: "Open folder"
            onClicked: prepareFolder.running = true
        }

        ChipSelector {
            options: ["best", "mp3", "flac"]
            value: root.format
            onSelected: value => SettingsData.s.music.downloadFormat = value
        }

        PanelButton {
            text: "Clear finished"
            enabled: root.jobs.length > root.active.length
            onClicked: MusicService.clearDownloads()
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 76
        radius: 8
        color: Theme.hover

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                TextBox {
                    id: link

                    Layout.fillWidth: true
                    placeholder: "Paste a Spotify or YouTube link, or type a search"
                    onAccepted: root.add()
                }

                PanelButton {
                    text: "Paste"
                    onClicked: paster.running = true
                }

                PanelButton {
                    text: "Download"
                    enabled: link.text.trim() !== ""
                    onClicked: root.add()
                }
            }

            Text {
                Layout.fillWidth: true
                text: root.status !== "" ? root.status
                    : "Spotify links download from a matching YouTube upload, or the artist's own SoundCloud upload when YouTube has no exact match. Best keeps its audio unchanged."
                elide: Text.ElideRight
                color: Theme.textDim
                font.pixelSize: 11
            }
        }

        Component.onCompleted: if (root.linkMode) link.forceActiveFocus()
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 2
        spacing: 8

        Icon {
            Layout.alignment: Qt.AlignTop
            Layout.preferredWidth: 16
            Layout.preferredHeight: 16
            source: "../icons/warning.svg"
            sourceSize: Qt.size(32, 32)
            fillMode: Image.PreserveAspectFit
            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1
                colorizationColor: Theme.adapt("#f9e2af")
            }
        }

        Text {
            Layout.fillWidth: true
            text: "Results can be wrong: matching may pick another mix or recording. Check each song after it downloads."
            color: Theme.textDim
            font.pixelSize: 12
            wrapMode: Text.WordWrap
        }
    }

    onLinkModeChanged: if (root.linkMode) link.forceActiveFocus()
    onVisibleChanged: if (root.visible && root.linkMode) link.forceActiveFocus()

    ListView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: 2
        boundsBehavior: Flickable.StopAtBounds
        model: jobModel

        delegate: Rectangle {
            id: row

            required property string jobId

            // The job itself is looked up rather than copied into the model, so
            // progress keeps updating the same delegate instead of rebuilding
            // the list (which reset the scroll and ate clicks on Cancel).
            readonly property var job: MusicService.jobs[row.jobId] ?? null

            width: ListView.view.width
            height: 54
            radius: 7
            color: Theme.fill("#141414")
            visible: row.job !== null

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        Layout.fillWidth: true
                        text: {
                            if (!row.job)
                                return "";
                            const files = row.job.files ?? [];
                            if (row.job.state === "done" && files.length > 0 && row.job.total <= 1)
                                return (row.job.message !== "" ? row.job.message + ": " : "")
                                    + files.map(path => path.split("/").pop()).join(", ");
                            return row.job.message !== "" ? row.job.message : (row.job.url ?? "");
                        }
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        color: Theme.text
                        font.pixelSize: 12
                    }

                    Text {
                        text: {
                            if (!row.job) return "";
                            if (row.job.state === "error") return "Failed";
                            if (row.job.state === "cancelled") return "Cancelled";
                            if (row.job.state === "done") {
                                if ((row.job.files ?? []).length === 0) return "No file";
                                return row.job.total > 1
                                    ? row.job.done + " / " + row.job.total + " tracks" : "Saved";
                            }
                            if (row.job.state === "queued") return "Waiting";
                            if (row.job.state === "resolving")
                                return (row.job.message || "").startsWith("Finding the closest match")
                                    ? "Matching…"
                                    : (row.job.message || "").startsWith("Searching")
                                        ? "Searching…" : "Looking up…";
                            if (row.job.state === "tagging") return "Tagging…";
                            if (row.job.total > 1) {
                                const saved = row.job.saved ?? 0;
                                const failed = row.job.failed ?? 0;
                                return saved + " / " + row.job.total + " saved"
                                    + (failed > 0 ? " · " + failed + " failed" : "");
                            }
                            if (row.job.progress <= 0) return "Starting…";
                            return Math.round(row.job.progress * 100) + "%";
                        }
                        color: row.job && (row.job.state === "error" || (row.job.state === "done"
                            && (row.job.files ?? []).length === 0)) ? Theme.adapt("#e08a8a") : Theme.textDim
                        font.pixelSize: 11
                        font.features: ({ "tnum": 1 })
                    }

                    PanelButton {
                        visible: row.job !== null && ["queued", "resolving", "downloading", "tagging"].includes(row.job.state)
                        text: "Cancel"
                        implicitHeight: 24
                        onClicked: MusicService.cancelDownload(row.job.id)
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    visible: row.job !== null && ["downloading", "tagging", "done"].includes(row.job.state)
                    implicitHeight: 3
                    radius: 1.5
                    color: Theme.fill("#2a2a2a")

                    Rectangle {
                        width: parent.width * Math.max(0, Math.min(1, row.job ? row.job.progress : 0))
                        height: parent.height
                        radius: parent.radius
                        color: row.job && row.job.state === "done" ? Theme.adapt("#8abf8a") : Theme.adapt("#bbbbbb")
                    }
                }
            }
        }
    }

    // Clipboard into the box, so a copied link needs no typing
    Process {
        id: paster

        command: ["wl-paste", "--no-newline", "--type", "text/plain"]

        stdout: StdioCollector {
            id: pasted
        }

        onExited: code => {
            if (code === 0 && pasted.text.trim() !== "") {
                link.text = pasted.text.trim();
                link.focusEnd();
            }
        }
    }

    Process {
        id: prepareFolder

        command: ["mkdir", "-p", MusicService.downloadDir]
        onExited: code => {
            if (code === 0)
                opener.running = true;
        }
    }

    Process {
        id: opener

        command: ["xdg-open", MusicService.downloadDir]
    }

    Text {
        Layout.fillWidth: true
        visible: root.jobs.length === 0
        horizontalAlignment: Text.AlignHCenter
        text: "Paste a Spotify or YouTube link above, or search by name. Downloads land in this folder and appear in Songs when finished."
        color: Theme.textDim
        font.pixelSize: 12
    }

    function add(): void {
        const text = link.text.trim();
        if (text === "")
            return;
        root.status = "";
        root.addRequested(text, root.format);
        link.text = "";
    }
}
