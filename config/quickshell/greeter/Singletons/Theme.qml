pragma Singleton
import QtQuick
import Quickshell

/**
 * Greeter palette. The login screen runs as the `greeter` user before any
 * session exists, so it cannot read the user's flags or generated theme files;
 * this is the static default scheme (ink dark), duplicated here rather than
 * imported so the greeter config stays self-contained.
 */
Singleton {
    readonly property color verm: "#b3a68c"
    readonly property color cream: "#d6d1c4"
    readonly property color bright: "#e4e1d9"
    readonly property color dim: "#85827a"
    readonly property color error: "#b36a5b"
    readonly property string font: "Inter"

    readonly property color fieldBg: Qt.rgba(214 / 255, 209 / 255, 196 / 255, 0.10)
    readonly property color fieldBorder: Qt.rgba(214 / 255, 209 / 255, 196 / 255, 0.30)
}
