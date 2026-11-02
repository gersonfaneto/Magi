pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "Singletons"

/**
 * Quickshell greeter: one plain xdg-toplevel, run by cage as the greetd
 * default session (see modules/wm/greeter.nix).
 *
 * cage has no wlr-layer-shell implementation, so a PanelWindow would never be
 * mapped (black screen with just the cursor). A FloatingWindow is a regular
 * toplevel, which cage maximizes to the output.
 */
ShellRoot {
    id: root

    FloatingWindow {
        id: win
        readonly property var scr: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null

        title: "Login"
        screen: win.scr
        color: "#151513"
        visible: true
        implicitWidth: win.scr ? win.scr.width : 1920
        implicitHeight: win.scr ? win.scr.height : 1080
        fullscreen: true

        /**
         * The same dot-matrix enso as the ink wallpaper, rendered into the
         * greeter's assets by assets/wallpapers/generate.py. The greeter runs
         * before any user session, so it cannot read the live wallpaper.
         */
        Image {
            anchors.fill: parent
            source: "assets/dark.png"
            fillMode: Image.PreserveAspectCrop
            smooth: true
            asynchronous: true
        }

        Greeter {
            anchors.fill: parent
        }
    }
}
