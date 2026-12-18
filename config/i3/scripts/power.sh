#!/bin/sh
# Menú de apagado estilo Glyph (rofi a pantalla completa, letras de puntos). ↑↓ elegir · Enter confirmar · Esc salir
pkill -x rofi && exit 0
up=$(awk '{s=int($1); printf "%02d:%02d", s/3600, (s%3600)/60}' /proc/uptime)
wins=$(i3-msg -t get_tree | jq '[.. | objects | select(.window? and .window_type? == "normal")] | length')
c=$(printf 'BLOQUEAR\nSUSPENDER\nAPAGAR\nREINICIAR\nCERRAR SESIÓN\n' |
    rofi -dmenu -i -p power -selected-row 2 -no-custom -theme ~/.config/rofi/power.rasi \
         -mesg "ENCENDIDO $up   ·   $wins VENTANAS ABIERTAS        ↑↓ ELEGIR   ↵ CONFIRMAR   ESC CANCELAR")
case "$c" in
    BLOQUEAR)        ~/.config/i3/scripts/lock.sh ;;
    SUSPENDER)       systemctl suspend ;;
    APAGAR)          systemctl poweroff ;;
    REINICIAR)       systemctl reboot ;;
    "CERRAR SESIÓN") i3-msg exit ;;
esac
