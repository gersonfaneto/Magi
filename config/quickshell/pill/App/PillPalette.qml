import QtQuick
import Quickshell
import "../Singletons"

/**
 * Keeps the desktop theme in step with the palette flags: picking a scheme or
 * tone in Settings re-renders every consumer through theme.py, the same entry
 * point setcolor/setbg and the login service use.
 */
Item {
    id: root

    property string appliedScheme: Flags.scheme
    property string appliedBg: Flags.bg

    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/theme.py"

    function run(args) {
        Quickshell.execDetached(["python3", root.script].concat(args));
    }

    function flush() {
        if (Flags.scheme !== appliedScheme) {
            appliedScheme = Flags.scheme;
            appliedBg = Flags.bg;
            run(["set", appliedScheme, appliedBg]);
            return;
        }
        if (Flags.bg !== appliedBg) {
            appliedBg = Flags.bg;
            run(["bg", appliedBg]);
        }
    }

    Timer {
        id: debounce
        interval: 200
        onTriggered: root.flush()
    }

    Connections {
        target: Flags
        function onSchemeChanged() { debounce.restart(); }
        function onBgChanged() { debounce.restart(); }
        function onAppThemeChanged() {
            Quickshell.execDetached(["python3", root.script, "apps", Flags.appTheme ? "on" : "off"]);
        }
    }
}
