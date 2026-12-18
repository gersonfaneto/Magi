#!/bin/sh
# Escritorio especial: si la app (instancia WM_CLASS $1) ya existe la muestra/oculta, si no la abre ($2)
if xdotool search --classname "$1" >/dev/null 2>&1; then
    i3-msg -q "[instance=\"$1\"] scratchpad show"
else
    sh -c "$2" &
fi
