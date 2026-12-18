#!/bin/sh
# GLYPH · Super+Shift+A: muestra/esconde AudioRelay (lo abre si no está corriendo)
if pgrep -f '[a]udiorelay.jar' >/dev/null; then
    i3-msg -q '[class="com-azefsw-audioconnect-desktop-app-MainKt"] scratchpad show'
else
    setsid -f audiorelay >/dev/null 2>&1
fi
