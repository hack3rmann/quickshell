import QtQuick
import Quickshell.Io
import qs.bar

Item {
    id: root
    required property string icon
    property int implicitSize: 19
    implicitWidth: implicitSize
    implicitHeight: implicitSize

    // A new source owns a fresh job and image. A slow previous request cannot
    // overwrite a newer tray state.
    Repeater {
        model: root.icon ? [root.icon] : []
        Item {
            id: job
            required property string modelData
            anchors.fill: parent
            property string result: ""
            readonly property var fallback: [modelData, ...Theme.iconCandidates(modelData).filter(url => url !== modelData)]

            function convert(args) {
                converter.command = ["qs-symbolic", "--tray", "--cache", "--size", String(root.implicitSize), ...args];
                converter.running = true;
            }

            function start() {
                const source = modelData;
                if (source.startsWith("image://icon/")) {
                    const [name, query] = source.slice("image://icon/".length).split("?");
                    const args = ["--icon-name", decodeURIComponent(name)];
                    if (query && query.startsWith("path="))
                        args.push("--theme-path", decodeURIComponent(query.slice(5)));
                    convert(args);
                } else if (source.startsWith("file://") || source.startsWith("/")) {
                    convert([source.startsWith("file://") ? decodeURIComponent(source.slice(7)) : source]);
                } else {
                    capture.active = true;
                }
            }

            Component.onCompleted: start()

            Process {
                id: converter
                stdout: StdioCollector {
                    waitForEnd: true
                    onStreamFinished: {
                        const path = text.trim();
                        if (path.startsWith("/"))
                            job.result = "file://" + path.split("/").map(encodeURIComponent).join("/");
                    }
                }
                onExited: code => {
                    // The app can supply a Qt-only theme or pixmap provider.
                    if (code !== 0 && !capture.active)
                        capture.active = true;
                }
            }

            Loader {
                id: capture
                active: false
                width: 64
                height: 64
                opacity: 0
                sourceComponent: Canvas {
                    id: canvas
                    property bool sent: false
                    onAvailableChanged: if (available) loadImage(job.modelData)
                    Component.onCompleted: if (available) loadImage(job.modelData)
                    onImageLoaded: requestPaint()
                    onPaint: {
                        if (sent || !isImageLoaded(job.modelData))
                            return;
                        const ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);
                        ctx.drawImage(job.modelData, 0, 0, width, height);
                    }
                    onPainted: {
                        if (!sent && isImageLoaded(job.modelData)) {
                            sent = true;
                            job.convert(["--canvas-png", toDataURL("image/png")]);
                        }
                    }
                }
            }

            ResolvedIcon {
                anchors.centerIn: parent
                implicitSize: root.implicitSize
                candidates: job.result ? [job.result, ...job.fallback] : job.fallback
            }
        }
    }
}
