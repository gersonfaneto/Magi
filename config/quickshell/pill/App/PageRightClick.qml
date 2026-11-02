import QtQuick
import "../Singletons"
import "app.js" as App

AppPage {
    id: page
    pageId: "rightclick"

    readonly property var choices: [
        {label: "Off", value: ""},
        {label: "Calendar", value: "calendar"},
        {label: "Emoji", value: "emoji"},
        {label: "Notes", value: "scratch"},
        {label: "Timer", value: "timer"},
        {label: "Wallpaper", value: "wallpaper"},
        {label: "Power", value: "power"}
    ]

    AppGroup {
        title: "Right-click walk"
        hint: "Always opens on media, then the timer; these name the stops after them"

        AppRow {
            label: "4th stop"
            key: "rightclick.slot4"
            AppSeg {
                options: page.choices
                value: Flags.cycleSlot4
                onPicked: (v) => Flags.cycleSlot4 = v
            }
        }
        AppRow {
            label: "5th stop"
            sub: "The last stop before the walk wraps home"
            key: "rightclick.slot5"
            AppSeg {
                options: page.choices
                value: Flags.cycleSlot5
                onPicked: (v) => Flags.cycleSlot5 = v
            }
        }
    }
}
