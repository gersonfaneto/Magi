pragma Singleton
import QtQuick
import Quickshell
import "../../pill/Singletons" as Pill

/**
 * Lock palette. The shared tokens come from the pill's Theme, which reads the
 * active bundle, so the lock follows the same scheme and tone without keeping
 * a second copy of the palette logic. Only lock-specific tokens live here.
 */
Singleton {
    readonly property color verm: Pill.Theme.verm
    readonly property color cream: Pill.Theme.cream
    readonly property color bright: Pill.Theme.bright
    readonly property color dim: Pill.Theme.dim
    readonly property string font: Pill.Theme.font
    readonly property color error: Pill.Dyn.error
    readonly property color surface: Pill.Dyn.surface
    readonly property color ok: Pill.Dyn.verm
    readonly property color warn: Pill.Dyn.error

    readonly property color fieldBg: Qt.alpha(bright, 0.10)
    readonly property color fieldBorder: Qt.alpha(cream, 0.30)
    readonly property color trackBg: Qt.alpha(cream, 0.16)
}
