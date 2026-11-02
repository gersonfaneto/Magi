import QtQuick
import "../Singletons"
import "app.js" as App

AppPage {
    id: page
    pageId: "dock"

    AppGroup {
        title: "Dock"
        hint: "The bottom bar of pinned and running apps"

        AppRow {
            label: "Show the dock"
            sub: "Pinned and running apps along the bottom edge"
            key: "dock.enabled"
            AppToggle {
                checked: Flags.dockEnabled
                onToggled: (checked) => Flags.dockEnabled = checked
            }
        }
        AppRow {
            label: "Auto-hide"
            sub: "Retract to a bottom reveal strip until the pointer finds it"
            key: "dock.autohide"
            visible: Flags.dockEnabled
            AppToggle {
                checked: Flags.dockAutoHide
                onToggled: (checked) => Flags.dockAutoHide = checked
            }
        }
        AppRow {
            label: "Minimal"
            sub: "Icons only -- no running-app titles under the chips"
            key: "dock.minimal"
            visible: Flags.dockEnabled
            AppToggle {
                checked: Flags.dockMinimal
                onToggled: (checked) => Flags.dockMinimal = checked
            }
        }
        AppRow {
            label: "Style"
            sub: "Transparent follows the pill palette; solid fills it in"
            key: "dock.style"
            visible: Flags.dockEnabled
            AppSeg {
                options: [{label: "Transparent", value: "transparent"}, {label: "Solid", value: "solid"}]
                value: Flags.dockStyle
                onPicked: (v) => Flags.dockStyle = v
            }
        }
        AppRow {
            label: "Scale"
            sub: "Icon and chip size"
            key: "dock.scale"
            visible: Flags.dockEnabled
            AppSlider {
                from: 0.6
                to: 1.6
                step: 0.05
                value: Flags.dockUiScale
                onMoved: (v) => Flags.dockUiScale = v
            }
        }
        AppRow {
            label: "Gap"
            sub: "Space between chips"
            key: "dock.gap"
            visible: Flags.dockEnabled && !Flags.dockAutoHide
            AppSlider {
                from: 0
                to: 3
                step: 0.1
                value: Flags.dockGap
                onMoved: (v) => Flags.dockGap = v
            }
        }
    }
}
