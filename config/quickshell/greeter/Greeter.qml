pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Greetd
import "Singletons"

/**
 * The login card: user name, password, clock and the greetd handshake. Kept
 * separate from the surface so the shell file only owns outputs and backdrop.
 *
 * Auth flow (see Quickshell.Services.Greetd):
 *   Inactive --createSession--> Authenticating --authMessage(secret)--> respond
 *   --success--> ReadyToLaunch --launch--> Quickshell exits, greetd starts the
 *   session. A failure drops back to Inactive and keeps the card up.
 */
Item {
    id: root

    readonly property string userName: Quickshell.env("GREETER_USER") || "gerson"
    readonly property var sessionCmd: {
        var fallback = ["uwsm", "start", "-e", "-D", "Hyprland", "hyprland.desktop"];
        try {
            var raw = Quickshell.env("GREETER_SESSION") || "";
            if (raw.length === 0)
                return fallback;
            var parsed = JSON.parse(raw);
            return (Array.isArray(parsed) && parsed.length > 0) ? parsed : fallback;
        } catch (e) {
            return fallback;
        }
    }
    readonly property var sessionEnv: [
        "XDG_SESSION_TYPE=wayland",
        "XDG_CURRENT_DESKTOP=Hyprland",
        "XDG_SESSION_DESKTOP=hyprland-uwsm",
        "PATH=/run/current-system/sw/bin:/run/wrappers/bin"
    ]

    property string errorText: ""
    property bool expecting: false
    property bool busy: false
    property bool launching: false
    /** Automatic re-arms since the last user action, capped at maxScanRetries. */
    property int scanRetries: 0
    property date now: new Date()

    readonly property int maxScanRetries: 3

    /** Nothing is running: the card can offer both the reader and the field. */
    readonly property bool idle: Greetd.available
        && Greetd.state === GreetdState.Inactive
        && !root.busy
        && !root.launching

    /** greetd is waiting on the reader, not on a password. */
    readonly property bool scanning: Greetd.available
        && Greetd.state === GreetdState.Authenticating
        && !root.expecting
        && !root.busy

    /**
     * Start greetd's PAM transaction. Called from the first keystroke or a
     * fingerprint tap, never at startup: greetd's stack puts pam_fprintd
     * before the password prompt (see
     * modules/profiles/hardware/fingerprint.nix), and its scan window would
     * otherwise run out while nobody is at the machine.
     */
    function startAuth(): void {
        if (root.launching || !Greetd.available || Greetd.state !== GreetdState.Inactive || root.busy)
            return;
        root.errorText = "";
        Greetd.createSession(root.userName);
    }

    /** Drop the current transaction, if any, and open a fresh scan window. */
    function restartScan(): void {
        if (root.launching || !Greetd.available)
            return;
        root.errorText = "";
        root.expecting = false;
        rearmTimer.stop();
        if (Greetd.state === GreetdState.Authenticating) {
            root.busy = true;
            Greetd.cancelSession();
            refinger.restart();
            return;
        }
        root.busy = false;
        root.startAuth();
    }

    /** Tap-to-scan: a user action, so it also resets the retry budget. */
    function fingerprint(): void {
        root.scanRetries = 0;
        pw.text = "";
        root.restartScan();
    }

    /** One automatic retry, only while the password field is empty. */
    function rearm(): void {
        if (!root.expecting || pw.text.length > 0 || root.scanRetries >= root.maxScanRetries)
            return;
        root.scanRetries += 1;
        root.restartScan();
    }

    // greetd answers the cancel in order, so only start once it is back to
    // Inactive; retrying beats the old one-shot delay when the daemon is slow.
    Timer {
        id: refinger
        interval: 150
        repeat: true
        onTriggered: {
            if (Greetd.state !== GreetdState.Inactive)
                return;
            stop();
            root.busy = false;
            root.startAuth();
        }
    }

    // Re-opens the scan window when the stack falls through to the password
    // prompt and nothing has been typed yet.
    Timer {
        id: rearmTimer
        interval: 3000
        onTriggered: root.rearm()
    }

    function submit(): void {
        root.errorText = "";
        if (root.expecting) {
            var value = pw.text;
            pw.text = "";
            root.expecting = false;
            root.busy = true;
            Greetd.respond(value);
            return;
        }
        // The scan is still running; onAuthMessage sends the buffered
        // password as soon as the stack reaches its password prompt.
        if (Greetd.state === GreetdState.Authenticating)
            return;
        if (Greetd.state === GreetdState.Inactive) {
            if (pw.text.length === 0)
                return;
            root.busy = true;
            Greetd.createSession(root.userName);
        }
    }

    Connections {
        target: Greetd

        function onAuthMessage(message, error, responseRequired, echoResponse) {
            if (error && message.length > 0)
                root.errorText = message;
            if (!responseRequired)
                return;
            root.expecting = true;
            if (pw.text.length > 0) {
                var value = pw.text;
                pw.text = "";
                root.expecting = false;
                root.busy = true;
                Greetd.respond(value);
                return;
            }
            pw.forceActiveFocus();
            if (root.scanRetries < root.maxScanRetries)
                rearmTimer.restart();
        }

        function onAuthFailure(message) {
            rearmTimer.stop();
            root.busy = false;
            root.expecting = false;
            pw.text = "";
            root.errorText = message.length > 0 ? message : "Authentication failed";
        }

        function onError(message) {
            rearmTimer.stop();
            root.busy = false;
            root.expecting = false;
            root.errorText = message.length > 0 ? message : "Greetd error";
        }

        function onReadyToLaunch() {
            root.launching = true;
            Greetd.launch(root.sessionCmd, root.sessionEnv, true);
        }

        function onStateChanged() {
            if (Greetd.state === GreetdState.Inactive && root.expecting === false)
                root.busy = false;
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.now = new Date()
    }

    Column {
        anchors.centerIn: parent
        width: Math.min(parent.width * 0.86, 340)
        spacing: 14

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 54
            height: 54
            radius: 27
            color: Theme.fieldBg
            border.width: 1
            border.color: Theme.fieldBorder

            GlyphIcon {
                anchors.centerIn: parent
                width: 24
                height: 24
                name: "lock"
                color: Theme.cream
            }
        }

        Item { width: 1; height: 4 }

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: Qt.formatTime(root.now, "HH:mm")
            color: Theme.bright
            font.family: Theme.font
            font.pixelSize: 58
            font.weight: Font.Light
        }

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: Qt.formatDate(root.now, "dddd, MMMM d")
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 15
        }

        Item { width: 1; height: 10 }

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: root.userName
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 17
            font.weight: Font.Medium
        }

        Rectangle {
            width: parent.width
            height: 46
            radius: 23
            color: Theme.fieldBg
            border.width: 1
            border.color: root.errorText.length > 0 ? Theme.error : Theme.fieldBorder

            TextInput {
                id: pw
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 46
                verticalAlignment: TextInput.AlignVCenter
                horizontalAlignment: TextInput.AlignHCenter
                echoMode: TextInput.Password
                passwordCharacter: "\u25cf"
                color: Theme.bright
                selectionColor: Theme.verm
                selectedTextColor: Theme.bright
                font.family: Theme.font
                font.pixelSize: 16
                enabled: Greetd.available && !root.busy
                onAccepted: root.submit()
                onTextEdited: {
                    rearmTimer.stop();
                    root.scanRetries = 0;
                    if (Greetd.state === GreetdState.Inactive && !root.busy && !root.launching)
                        root.startAuth();
                }
                Component.onCompleted: forceActiveFocus()

                Text {
                    anchors.centerIn: parent
                    visible: pw.text.length === 0
                    text: root.busy ? "Checking..." : "Password"
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 15
                }
            }

            /** Tap to drop a stale password prompt and give the reader a fresh window. */
            GlyphIcon {
                id: fingerIcon
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                width: 20
                height: 20
                name: "fingerprint"
                stroke: 1.8
                color: root.errorText.length > 0
                    ? Theme.error
                    : (fingerArea.containsMouse || root.scanning ? Theme.cream : Theme.dim)

                MouseArea {
                    id: fingerArea
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.fingerprint()
                }
            }
        }

        Item {
            width: parent.width
            height: fingerHintText.implicitHeight
            visible: (root.scanning || root.idle) && pw.text.length === 0 && root.errorText.length === 0

            Row {
                id: fingerHint
                anchors.centerIn: parent
                spacing: 8

                Item {
                    width: 14
                    height: fingerHintText.implicitHeight

                    GlyphIcon {
                        id: fingerHintIcon
                        anchors.centerIn: parent
                        width: 14
                        height: 14
                        name: "fingerprint"
                        stroke: 1.6
                        color: Theme.cream
                        opacity: 1
                    }
                }

                Text {
                    id: fingerHintText
                    text: root.scanning ? "touch the sensor" : "touch the sensor or type a password"
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 12
                    font.letterSpacing: 0.5
                }
            }

            SequentialAnimation {
                running: root.scanning
                loops: Animation.Infinite
                NumberAnimation { target: fingerHintIcon; property: "opacity"; to: 0.35; duration: 900; easing.type: Easing.InOutSine }
                NumberAnimation { target: fingerHintIcon; property: "opacity"; to: 1.0; duration: 900; easing.type: Easing.InOutSine }
                onStopped: fingerHintIcon.opacity = 1
            }
        }

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            visible: root.errorText.length > 0
            text: root.errorText
            color: Theme.error
            font.family: Theme.font
            font.pixelSize: 13
            wrapMode: Text.WordWrap
        }

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            visible: !Greetd.available
            text: "greetd is not available"
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 12
        }
    }
}
