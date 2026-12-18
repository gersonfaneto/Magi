#!/bin/sh
# Volumen / brillo con aviso tipo barra (dunst). $1 = vol|mic|bri, $2 = up|down|mute
case "$1:$2" in
    vol:up)   pactl set-sink-mute @DEFAULT_SINK@ 0; pactl set-sink-volume @DEFAULT_SINK@ +5% ;;
    vol:down) pactl set-sink-volume @DEFAULT_SINK@ -5% ;;
    vol:mute) pactl set-sink-mute @DEFAULT_SINK@ toggle ;;
    mic:mute) pactl set-source-mute @DEFAULT_SOURCE@ toggle
              m=$(pactl get-source-mute @DEFAULT_SOURCE@ | awk '{print $2}')
              notify-send -a osd -h string:x-dunst-stack-tag:mic "micrófono" "$( [ "$m" = yes ] && echo apagado || echo encendido)"; exit ;;
    bri:up)   [ -n "$(ls -A /sys/class/backlight 2>/dev/null)" ] || exit 0; brightnessctl -q set +5% ;;
    bri:down) [ -n "$(ls -A /sys/class/backlight 2>/dev/null)" ] || exit 0; brightnessctl -q set 5%- ;;
esac
if [ "$1" = vol ]; then
    exit 0          # el volumen lo muestra la isla (panels.py · Island), sin notificación
else
    [ -n "$(ls -A /sys/class/backlight 2>/dev/null)" ] || exit 0
    b=$(( $(brightnessctl get) * 100 / $(brightnessctl max) ))
    notify-send -a osd -h string:x-dunst-stack-tag:osd -h int:value:"$b" "brillo · $b"
fi
