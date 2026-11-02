pragma ComponentBehavior: Bound

import QtQuick
import "../Singletons"
import "app.js" as App

/**
 * Ink is the only scheme, so this surface is a light/dark choice with a
 * preview of each tone: its bundled wallpaper, its background and its
 * palette. Picking a row applies it through Flags, which routes back through
 * theme.py -- the picker never writes flags itself.
 */
AppPage {
    id: page
    pageId: "theme"

    readonly property var theme: Themes.themes.length > 0 ? Themes.themes[0] : null

    readonly property var tones: {
        var out = [];
        if (!page.theme)
            return out;
        for (var j = 0; j < page.theme.tones.length; j++)
            out.push({
                scheme: page.theme.name,
                editor: page.theme.editor,
                tone: page.theme.tones[j].tone,
                preview: page.theme.tones[j]
            });
        return out;
    }

    function wallpaperFor(name, tone) {
        for (var i = 0; i < Walls.entries.length; i++) {
            var entry = Walls.entries[i];
            if (entry.theme === name && entry.name.indexOf(tone) === 0)
                return "file://" + entry.path;
        }
        return "";
    }

    /** The colours worth showing: text, accent and the six terminal hues. */
    function swatches(preview) {
        var out = [preview.foreground, preview.primary];
        var ansi = preview.ansi || [];
        for (var i = 1; i < 7; i++)
            if (ansi[i])
                out.push(ansi[i]);
        return out;
    }

    function toneLabel(tone) {
        return String(tone).charAt(0).toUpperCase() + String(tone).slice(1);
    }

    AppGroup {
        title: "Ink"
        hint: "The only scheme: e-ink neutrals with muted accents for editors, diffs and diagnostics"

        AppInfoBlock {
            rows: [
                ["Scheme", page.theme ? page.theme.name : "ink"],
                ["Editor", page.theme ? page.theme.editor : "ink"],
                ["Tones", page.tones.map(t => t.tone).join(", ")],
                ["Wallpapers", page.tones.filter(t => page.wallpaperFor(t.scheme, t.tone).length > 0).length]
            ]
        }
    }

    AppGroup {
        title: "Tones"
        hint: "Picking a tone applies it everywhere and swaps in its wallpaper"

        Repeater {
            model: page.tones

            AppRow {
                id: trow
                required property var modelData

                readonly property bool selected: Flags.scheme === modelData.scheme && Flags.bg === modelData.tone

                label: page.toneLabel(modelData.tone) + (trow.selected ? " / active" : "")
                sub: trow.selected ? "The tone in use" : "Click to apply"
                clickable: true
                onClicked: {
                    Flags.scheme = modelData.scheme;
                    Flags.bg = modelData.tone;
                }

                Rectangle {
                    width: 220 * trow.s
                    height: 64 * trow.s
                    radius: 9 * trow.s
                    color: trow.modelData.preview.background
                    border.width: trow.selected ? 2 : 1
                    border.color: trow.selected ? Theme.vermLit : Qt.alpha(Theme.cream, 0.14)
                    clip: true

                    Image {
                        anchors.fill: parent
                        source: page.wallpaperFor(trow.modelData.scheme, trow.modelData.tone)
                        fillMode: Image.PreserveAspectCrop
                        smooth: true
                        mipmap: true
                        asynchronous: true
                        sourceSize.width: 440
                    }

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 6 * trow.s
                        width: dots.width + 12 * trow.s
                        height: dots.height + 8 * trow.s
                        radius: height / 2
                        color: Qt.alpha(trow.modelData.preview.background, 0.82)

                        Row {
                            id: dots
                            anchors.centerIn: parent
                            spacing: 3 * trow.s

                            Repeater {
                                model: page.swatches(trow.modelData.preview)

                                Rectangle {
                                    required property var modelData
                                    width: 8 * trow.s
                                    height: 8 * trow.s
                                    radius: 2 * trow.s
                                    color: modelData
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
