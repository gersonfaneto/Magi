pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "../Singletons"
import "app.js" as App

/**
 * About this Magi checkout, with a read-only preview of what upstream has.
 * Applying an update stays in a terminal: the shell has no business rebuilding
 * the system it runs on.
 */
AppPage {
    id: page
    pageId: "updates"
    resettable: false

    readonly property string checkout: Quickshell.env("MAGI_DIR") || "/etc/magi"

    property string version: ""
    property string host: ""
    property string head: ""
    property string preview: ""
    property bool checking: false
    property bool failed: false

    function check() {
        if (checking)
            return;
        checking = true;
        failed = false;
        preview = "";
        checkProc.running = true;
    }

    Process {
        id: versionProc
        running: true
        command: ["magi", "version"]
        stdout: StdioCollector {
            onStreamFinished: page.version = this.text.trim()
        }
    }

    Process {
        id: headProc
        running: true
        command: ["git", "-C", page.checkout, "log", "-1", "--format=%h %cs %s"]
        stdout: StdioCollector {
            onStreamFinished: page.head = this.text.trim()
        }
    }

    FileView {
        path: "file:///etc/hostname"
        printErrors: false
        onLoaded: page.host = text().trim()
    }

    Process {
        id: checkProc
        command: ["magi", "sup"]
        stdout: StdioCollector {
            id: out
        }
        stderr: StdioCollector {
            id: err
        }
        onExited: (code) => {
            page.checking = false;
            page.failed = code !== 0;
            page.preview = (out.text + err.text).trim();
        }
    }

    AppGroup {
        title: "Installed"

        AppRow {
            label: "Magi"
            sub: page.version
        }
        AppRow {
            label: "Host"
            sub: page.host
        }
        AppRow {
            label: "Checkout"
            sub: page.head
        }
    }

    AppGroup {
        title: "Updates"
        hint: "magi sup only previews; run magi pull and magi sync switch in a terminal to apply"

        AppRow {
            label: page.checking ? "Checking..." : page.failed ? "Could not check" : "Pending changes"
            sub: "What upstream would change in the flake inputs"
            key: "updates.check"

            AppButton {
                text: page.checking ? "Checking..." : "Check now"
                enabled: !page.checking
                onClicked: page.check()
            }
        }

        AppRow {
            block: true
            visible: page.preview.length > 0

            Text {
                width: parent.width
                text: page.preview
                color: page.failed ? Theme.danger : Theme.subtle
                font.family: Theme.fontMono
                font.pixelSize: Math.max(9, Theme.fs.meta * page.s)
                wrapMode: Text.WrapAnywhere
            }
        }
    }
}
