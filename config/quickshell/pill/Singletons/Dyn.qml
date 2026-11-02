pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * The active palette bundle. theme.py copies the selected scheme/tone to
 * current.json, so every surface reads the same role names without knowing the
 * source. The defaults are the default scheme (nano dark), used for the first
 * frame before the file loads.
 */
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string stateDir: Quickshell.env("XDG_STATE_HOME") || (home + "/.local/state")

    readonly property string scheme: adapter.scheme
    readonly property string key: adapter.key
    readonly property string path: stateDir + "/quickshell/palettes/current.json"

    readonly property string surface: adapter.surface
    readonly property string surfaceContainerLow: adapter.surface_container_low
    readonly property string surfaceContainerHigh: adapter.surface_container_high
    readonly property string surfaceContainerHighest: adapter.surface_container_highest
    readonly property string primary: adapter.primary
    readonly property string primaryContainer: adapter.primary_container
    readonly property string onPrimaryContainer: adapter.on_primary_container
    readonly property string outlineVariant: adapter.outline_variant
    readonly property string cream: adapter.cream
    readonly property string bright: adapter.bright
    readonly property string subtle: adapter.subtle
    readonly property string dim: adapter.dim
    readonly property string faint: adapter.faint
    readonly property string iconDim: adapter.icon_dim
    readonly property string tickRest: adapter.tick_rest
    readonly property string error: adapter.error

    readonly property color onGlow: adapter.on_glow
    readonly property color verm: adapter.verm
    readonly property color vermLit: adapter.verm_lit
    readonly property color vermDeep: adapter.verm_deep
    readonly property color cardTop: adapter.card_top
    readonly property color cardBot: adapter.card_bot
    readonly property color border: adapter.border
    readonly property color tileBg: adapter.tile_bg
    readonly property color vermDim: adapter.verm_dim
    readonly property color vermDimDeep: adapter.verm_dim_deep
    readonly property color vermBurn: adapter.verm_burn
    readonly property color flameCore: adapter.flame_core
    readonly property color flameGlow: adapter.flame_glow
    readonly property string flameInk: adapter.flame_ink
    readonly property string flameEmber: adapter.flame_ember
    readonly property string flameBurn: adapter.flame_burn
    readonly property string flameTip: adapter.flame_tip
    readonly property color todayWarm: adapter.today_warm
    readonly property color ghost: adapter.ghost

    FileView {
        id: file
        path: root.path
        blockLoading: false
        watchChanges: true
        printErrors: false

        onFileChanged: reload()

        JsonAdapter {
            id: adapter
            property string key: "ink-dark"
            property string scheme: "ink"
            property string surface: "#151513"
            property string surface_container_low: "#1a1a17"
            property string surface_container_high: "#242421"
            property string surface_container_highest: "#2c2c28"
            property string primary: "#b3a68c"
            property string primary_container: "#5c5649"
            property string on_primary_container: "#ddd7cb"
            property string outline_variant: "#3f3e3a"
            property string cream: "#d6d1c4"
            property string bright: "#e4e1d9"
            property string subtle: "#aca89d"
            property string dim: "#85827a"
            property string faint: "#66645d"
            property string icon_dim: "#bfbaaf"
            property string tick_rest: "#9c998f"
            property string error: "#b36a5b"
            property string on_glow: "#c6bca9"
            property string verm: "#938873"
            property string verm_lit: "#b3a68c"
            property string verm_deep: "#5c5649"
            property string card_top: "#242421"
            property string card_bot: "#1a1a17"
            property string border: "#3f3e3a"
            property string tile_bg: "#151513"
            property string verm_dim: "#766e5c"
            property string verm_dim_deep: "#514b3f"
            property string verm_burn: "#534d42"
            property string flame_core: "#e2ddd3"
            property string flame_glow: "#c6bca9"
            property string flame_ink: "#b3a68c"
            property string flame_ember: "#5c5649"
            property string flame_burn: "#5c5649"
            property string flame_tip: "#ddd7cb"
            property string today_warm: "#d5cec0"
            property string ghost: "#2c2c28"
        }
    }
}
