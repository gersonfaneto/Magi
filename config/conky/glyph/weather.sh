#!/bin/sh
# GLYPH · clima para el Home y el Deck. Consulta wttr.in (ubicación por IP) y guarda caché 15 min.
#   weather       → temp|descripción|mín|máx|código   (lo lee el Home de conky)
#   weather.json  → respuesta completa: pronóstico, amanecer/atardecer, sensación, viento (lo lee el Deck)
c="${XDG_CACHE_HOME:-$HOME/.cache}/glyph"; f="$c/weather"; j="$c/weather.json"; mkdir -p "$c"
if [ ! -s "$j" ] || [ -n "$(find "$j" -mmin +15 2>/dev/null)" ]; then
    if curl -sf -m 8 'https://wttr.in/?format=j1&lang=es' -o "$j.tmp" && jq -e .current_condition "$j.tmp" >/dev/null 2>&1; then
        mv "$j.tmp" "$j"
        jq -r '[.current_condition[0].temp_C, .current_condition[0].lang_es[0].value,
                .weather[0].mintempC, .weather[0].maxtempC, .current_condition[0].weatherCode] | join("|")' "$j" > "$f"
    fi
    rm -f "$j.tmp"
fi
cat "$f" 2>/dev/null
