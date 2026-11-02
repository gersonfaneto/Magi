pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * The active palette bundle, the same current.json the pill and the lock read.
 * theme.py copies the selected scheme/tone there, so the passphrase card
 * follows the session without knowing where the colours came from. The
 * defaults are the default scheme (ink dark), used for the first frame before
 * the file loads.
 */
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string stateDir: Quickshell.env("XDG_STATE_HOME") || (home + "/.local/state")
    readonly property string path: stateDir + "/quickshell/palettes/current.json"

    readonly property color cream: adapter.cream
    readonly property color bright: adapter.bright
    readonly property color subtle: adapter.subtle
    readonly property color dim: adapter.dim
    readonly property color faint: adapter.faint
    readonly property color verm: adapter.verm
    readonly property color vermLit: adapter.verm_lit
    readonly property color vermDeep: adapter.verm_deep
    readonly property color cardTop: adapter.card_top
    readonly property color cardBot: adapter.card_bot
    readonly property color border: adapter.border

    FileView {
        id: file
        path: root.path
        blockLoading: false
        watchChanges: true
        printErrors: false

        onFileChanged: reload()

        JsonAdapter {
            id: adapter
            property string cream: "#d6d1c4"
            property string bright: "#e4e1d9"
            property string subtle: "#aca89d"
            property string dim: "#85827a"
            property string faint: "#66645d"
            property string verm: "#938873"
            property string verm_lit: "#b3a68c"
            property string verm_deep: "#5c5649"
            property string card_top: "#242421"
            property string card_bot: "#1a1a17"
            property string border: "#3f3e3a"
        }
    }
}
