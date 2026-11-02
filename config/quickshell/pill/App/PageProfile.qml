import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"
import "app.js" as App

AppPage {
    id: page
    pageId: "profile"

    readonly property string user: Quickshell.env("USER") || ""

    property string distro: ""
    FileView {
        path: "file:///etc/os-release"
        printErrors: false
        onLoaded: {
            const lines = text().split("\n");
            for (const line of lines)
                if (line.indexOf("PRETTY_NAME=") === 0)
                    page.distro = line.slice(12).replace(/^"|"$/g, "");
        }
    }

    property string host: ""
    FileView {
        path: "file:///etc/hostname"
        printErrors: false
        onLoaded: page.host = text().trim()
    }

    property string kernel: ""
    Process {
        running: true
        command: ["uname", "-r"]
        stdout: SplitParser { onRead: (line) => page.kernel = line.trim() }
    }

    property string uptime: ""
    Process {
        running: true
        command: ["uptime", "-p"]
        stdout: SplitParser { onRead: (line) => page.uptime = line.trim() }
    }

    property string memory: ""
    FileView {
        path: "file:///proc/meminfo"
        printErrors: false
        onLoaded: {
            let total = 0, avail = 0;
            const lines = text().split("\n");
            for (const line of lines) {
                const m = line.match(/^(\w+):\s+(\d+)/);
                if (!m)
                    continue;
                if (m[1] === "MemTotal")
                    total = parseInt(m[2]);
                if (m[1] === "MemAvailable")
                    avail = parseInt(m[2]);
            }
            if (total > 0)
                page.memory = ((total - avail) / 1048576).toFixed(1) + " / " + (total / 1048576).toFixed(1) + " GiB";
        }
    }

    AppGroup {
        title: "Machine"

        AppRow {
            label: "User"
            sub: page.user
        }
        AppRow {
            label: "Host"
            sub: page.host
        }
        AppRow {
            label: "System"
            sub: page.distro
        }
        AppRow {
            label: "Kernel"
            sub: page.kernel
        }
    }

    AppGroup {
        title: "Session"

        AppRow {
            label: "Uptime"
            sub: page.uptime
        }
        AppRow {
            label: "Memory"
            sub: page.memory
        }
    }
}
