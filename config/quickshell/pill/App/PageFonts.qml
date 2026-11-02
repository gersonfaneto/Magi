pragma ComponentBehavior: Bound

import QtQuick
import "../Singletons"
import "app.js" as App

AppPage {
    id: page
    pageId: "fonts"

    property string query: ""

    /** The only Noto families kept; the hundreds of per-script variants never serve as a UI font. */
    readonly property var notoKeep: ["Noto Sans", "Noto Serif", "Noto Sans Mono"]

    /** Deduped, sorted and pre-lowercased once; only the query filter re-runs. */
    readonly property var baseFamilies: {
        var seen = {};
        var out = [];
        var all = Theme.fontFamilies;
        for (var i = 0; i < all.length; i++) {
            var fam = all[i];
            if (!fam || fam.charAt(0) === ".")
                continue;
            if (fam.indexOf("Noto ") === 0 && page.notoKeep.indexOf(fam) < 0)
                continue;
            if (seen[fam])
                continue;
            seen[fam] = true;
            out.push({family: fam, hay: fam.toLowerCase()});
        }
        out.sort(function (a, b) { return a.hay < b.hay ? -1 : 1; });
        return out;
    }

    readonly property var families: {
        var q = page.query.trim().toLowerCase();
        var rows = [{family: "", label: "System default (Inter)", reset: true}];
        for (var k = 0; k < page.baseFamilies.length; k++) {
            var f = page.baseFamilies[k];
            if (q.length === 0 || f.hay.indexOf(q) >= 0)
                rows.push({family: f.family, label: f.family, reset: false});
        }
        return rows;
    }

    AppGroup {
        title: "UI font"
        hint: "Applied everywhere, including this window"

        AppRow {
            block: true
            key: "fonts.search"
            AppField {
                fieldWidth: parent.width
                placeholder: "Search " + Theme.fontFamilies.length + " families"
                onEdited: (t) => page.query = t
            }
        }
    }

    AppGroup {
        title: "Families"

        Repeater {
            model: page.families

            AppRow {
                id: frow
                required property var modelData

                readonly property bool selected: (Flags.uiFont.length === 0 && modelData.reset) || Flags.uiFont === modelData.family

                label: modelData.label
                sub: modelData.reset ? "Falls back to the bundled Inter" : ""
                clickable: true
                onClicked: Flags.uiFont = modelData.family

                Text {
                    text: "Aa 0123"
                    color: frow.selected ? Theme.vermLit : Theme.subtle
                    font.family: frow.modelData.reset ? Theme.font : frow.modelData.family
                    font.pixelSize: Theme.fs.body * frow.s
                }
            }
        }
    }
}
