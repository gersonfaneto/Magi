#!/bin/sh
# GLYPH · dunst llama a esto con cada notificación (regla [glyph_island] en ~/.config/dunst/dunstrc):
# la manda a la isla (panels.py · Island) por una FIFO. dunst ya no la dibuja, solo la guarda en el historial.
F="/tmp/glyph-island-$USER.fifo"
[ -p "$F" ] || exit 0
line=$(jq -nc --arg app "$DUNST_APP_NAME" --arg summary "$DUNST_SUMMARY" --arg body "$DUNST_BODY" \
    --arg icon "$DUNST_ICON_PATH" --arg urgency "$DUNST_URGENCY" --arg id "$DUNST_ID" \
    --arg entry "$DUNST_DESKTOP_ENTRY" \
    '{app:$app, summary:$summary, body:$body, icon:$icon, urgency:$urgency, id:$id, entry:$entry}')
# si la isla no está leyendo, no quedarse colgado
timeout 1 sh -c 'printf "%s\n" "$1" > "$2"' _ "$line" "$F"
exit 0
