import QtQuick
import "../Singletons"
import "PillDefaults.js" as Defaults
import "app.js" as App

AppPage {
    id: page
    pageId: "appearance"

    readonly property var allModules: (Flags.idleModules || []).concat(Flags.hoverModules || [])
    readonly property bool hasGlyph: allModules.indexOf("glyph") >= 0
    readonly property bool hasBars: hasGlyph || allModules.indexOf("musicbars") >= 0

    function glyphCount(t) {
        return Array.from(String(t)).length;
    }

    Connections {
        target: Flags
        function onRestGlyphChanged() {
            if (!glyphField.input.activeFocus)
                glyphField.text = Flags.restGlyph;
        }
    }

    function set(k, v) {
        if (!Defaults.same(Flags[k], v))
            Flags[k] = Defaults.clone(v);
    }

    /** GTK theming stays as it is: the installer turns it on, so neither state is the obvious default. */
    function reset() {
        for (const k of Defaults.appearanceKeys)
            if (k !== "appTheme")
                set(k, Defaults.flags[k]);
    }

    function reveal(key) {
        if (key === "app.glyphText" && !Flags.showGlyphs)
            key = "app.glyphs";
        const row = rowMap[key];
        if (!row)
            return false;
        if (row.group && row.advanced && !row.group.showMore)
            row.group.expandNow();
        if (App.shell)
            App.shell.scrollToItem(row, true);
        return true;
    }

    AppGroup {
        title: "Palette"

        AppRow {
            label: "Theme"
            sub: "Browse every scheme and tone, with a live preview"
            key: "app.theme"

            AppButton {
                s: page.s
                text: "Browse"
                onClicked: App.open("theme")
            }
        }

        AppRow {
            label: "Tone"
            sub: "Dark or light surfaces"
            key: "app.tone"

            AppSeg {
                s: page.s
                options: [{ label: "Dark", value: "dark" }, { label: "Light", value: "light" }]
                value: Flags.bg
                onPicked: (v) => Flags.bg = v
            }
        }

        advanced: [
            AppRow {
                label: "Theme GTK apps"
                sub: "GTK apps follow the pill palette"
                key: "app.gtk"

                AppToggle {
                    s: page.s
                    checked: Flags.appTheme
                    onToggled: (on) => Flags.appTheme = on
                }
            },
            AppRow {
                label: "Random wallpaper"
                sub: "Which screens Super + B repaints"
                key: "app.wallScope"

                AppSeg {
                    s: page.s
                    options: [{ label: "All monitors", value: "all" }, { label: "Under cursor", value: "cursor" }]
                    value: Flags.randomScope
                    onPicked: (v) => Flags.randomScope = v
                }
            }
        ]
    }

    AppGroup {
        title: "Glyphs and music"

        AppRow {
            label: "Show glyphs"
            sub: Flags.showGlyphs ? "Japanese characters in the pill, its menus and page titles"
                : "Off: icons stand in for the Japanese characters"
            key: "app.glyphs"

            AppToggle {
                s: page.s
                checked: Flags.showGlyphs
                onToggled: (on) => Flags.showGlyphs = on
            }
        }

        AppRow {
            visible: Flags.showGlyphs
            label: "Rest glyph"
            sub: page.hasGlyph ? "The character the Glyph module shows, one or two"
                : "Shows in the Glyph module, which your pill doesn't use"
            key: "app.glyphText"

            AppField {
                id: glyphField
                s: page.s
                fieldWidth: 64
                glyph: true
                maxLength: 4
                text: Flags.restGlyph
                valid: page.glyphCount(text.trim()) >= 1 && page.glyphCount(text.trim()) <= 2
                onAccepted: (t) => {
                    const v = t.trim();
                    if (page.glyphCount(v) >= 1 && page.glyphCount(v) <= 2)
                        page.set("restGlyph", v);
                    else
                        glyphField.text = Flags.restGlyph;
                }
            }
        }

        AppRow {
            label: "Music visualizer"
            sub: page.hasBars ? "Bars move with the music while something plays"
                : "Needs the Glyph or Music bars module in your pill"
            key: "app.viz"

            Row {
                spacing: 12 * page.s

                AppButton {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !page.hasBars
                    s: page.s
                    small: true
                    icon: "plus"
                    text: "Add to idle"
                    onClicked: {
                        page.set("idleModules", (Flags.idleModules || []).concat(["musicbars"]));
                        page.set("musicViz", true);
                        App.toast("Music bars added to the idle pill");
                    }
                }
                AppToggle {
                    anchors.verticalCenter: parent.verticalCenter
                    s: page.s
                    checked: Flags.musicViz
                    onToggled: (on) => Flags.musicViz = on
                }
            }
        }

        advanced: [
            AppRow {
                label: "Music bars"
                sub: "How many bars the visualizer draws"
                key: "app.bars"

                AppSeg {
                    s: page.s
                    options: [{ label: "3", value: 3 }, { label: "5", value: 5 }, { label: "7", value: 7 }]
                    value: Flags.musicBars
                    onPicked: (v) => Flags.musicBars = v
                }
            }
        ]
    }

    AppGroup {
        title: "Type and icons"

        AppRow {
            label: "UI font"
            sub: Flags.uiFont.length > 0 ? Flags.uiFont : "Inter (default)"
            key: "app.font"

            AppButton {
                s: page.s
                text: "Browse"
                onClicked: App.open("fonts")
            }
        }

        advanced: [
            AppRow {
                label: "Line weight"
                sub: "How thick every icon line is drawn"
                key: "app.lineWeight"

                AppSlider {
                    s: page.s
                    from: 0.75
                    to: 1.4
                    step: 0.05
                    decimals: 2
                    unit: "×"
                    value: Flags.iconWeight
                    onMoved: (v) => Flags.iconWeight = v
                    onCommitted: (v) => page.set("iconWeight", v)
                }
            }
        ]
    }

    AppGroup {
        title: "Motion"

        AppRow {
            label: "Reduce motion"
            sub: "Shapes change in place and only fade; nothing slides, bounces or loops"
            key: "app.reduceMotion"

            AppToggle {
                s: page.s
                checked: Flags.reduceMotion
                onToggled: (on) => Flags.reduceMotion = on
            }
        }
    }
}
