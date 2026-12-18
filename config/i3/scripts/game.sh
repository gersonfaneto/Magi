#!/bin/sh
# Modo juego (como el de Glyph): sin compositor, sin Home animado, sin notificaciones, sin huecos entre ventanas.
# Otra vez = todo vuelve. Útil con la GT 710, que va justa.
flag="/tmp/glyph-game-$USER"
if [ -f "$flag" ]; then
    rm -f "$flag"
    picom -b --config ~/.config/picom/picom.conf
    dunstctl set-paused false
    glyph-python ~/.config/glyph/apply.py windows   # márgenes de Prefs + huecos de la isla, el dock y las pestañas
    notify-send -a osd "modo juego" "desactivado"
else
    touch "$flag"
    notify-send -a osd "modo juego" "activado"
    sleep 1
    pkill -x picom
    pkill -f 'conky -c .*/glyph/glyph.conf'
    dunstctl set-paused true
    i3-msg -q 'gaps inner all set 0'   # el exterior no: arriba y abajo reservan la isla y el dock
fi
