#!/bin/sh
# GLYPH · i3 — arranque ordenado del rice (exec_always desde i3):
#   1) colocar los monitores  2) poner el fondo  3) barra vertical + Home (conky)
# Polybar ya no se usa: no admite barras verticales y su dock se comía el monitor.
pkill -x polybar   # por si quedara alguna de antes; ya no se usa
# cursor: punto negro con borde blanco (~/.local/share/icons/glyph-dot)
xrdb -merge ~/.Xresources 2>/dev/null
# fuentes enlazadas desde el checkout (Doto, Space Grotesk/Mono, Weather Icons)
fc-cache >/dev/null 2>&1 || true
# paleta de las apps (foot, zsh, tmux, nvim…) desde el bundle activo
setsid -f magi theme apply >/dev/null 2>&1 || true
xsetroot -cursor_name left_ptr
~/.config/i3/scripts/monitors.sh
# preferencias de Prefs (Super+I): teclado, ratón, bloqueo, gaps, animaciones…
glyph-python ~/.config/glyph/apply.py all
~/.config/i3/scripts/wallpaper.sh
~/.config/i3/scripts/home.sh
# margen izquierdo solo en el monitor de la barra (sigue a los workspaces aunque cambien de monitor)
pkill -f 'scripts/[b]ar-gaps.py'
setsid -f glyph-python ~/.config/i3/scripts/bar-gaps.py >/dev/null 2>&1
# paneles Quick (Super+N / Super+A / borde derecho) y Deck (Super+Espacio / borde inferior)
# cerrar el proceso anterior (si no muere en 2 s, a la fuerza): si sigue vivo, el nuevo le pasa
# las órdenes a él y se queda funcionando el código viejo
for p in $(pgrep -x python3); do grep -q 'glyph/panels\.py' /proc/$p/cmdline 2>/dev/null && kill $p; done
for i in 1 2 3 4 5 6 7 8 9 10; do pgrep -f 'glyph/[p]anels\.py' >/dev/null || break; sleep 0.2; done
pkill -9 -f 'glyph/[p]anels\.py'
setsid -f glyph-python ~/.config/glyph/panels.py daemon >/dev/null 2>&1
# bandeja de iconos de apps (dentro de la barra, debajo del reloj)
# esperar a que la anterior suelte la selección del tray: si no, la nueva arranca y muere sin iconos
pkill -x stalonetray
for i in 1 2 3 4 5 6 7 8 9 10; do pgrep -x stalonetray >/dev/null || break; sleep 0.1; done
pkill -9 -x stalonetray 2>/dev/null
for i in 1 2 3 4 5; do
    setsid -f stalonetray -c ~/.config/glyph/stalonetrayrc >/dev/null 2>&1
    sleep 0.6
    pgrep -x stalonetray >/dev/null && break
done
