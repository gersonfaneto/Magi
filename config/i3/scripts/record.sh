#!/bin/sh
# Grabar pantalla. Mismo atajo otra vez = detener. $1 = full|area, $2 = audio (opcional). Videos en la carpeta de vídeos
pid=/tmp/glyph-rec-$USER.pid
vdir="$(xdg-user-dir VIDEOS 2>/dev/null || echo "$HOME/Vídeos")"
if [ -f "$pid" ] && kill -INT "$(cat "$pid")" 2>/dev/null; then
    rm -f "$pid"; notify-send -a rec "grabación" "guardada en $vdir"; exit 0
fi
mkdir -p "$vdir"; out="$vdir/rec-$(date +%Y%m%d-%H%M%S).mp4"
if [ "$1" = area ]; then
    g=$(slop -f "%wx%h %x,%y" -c 0.95,0.95,0.95,1 -b 2) || exit 0
    size=${g% *}; off=${g#* }
else
    size=$(xdpyinfo 2>/dev/null | awk '/dimensions/{print $2}'); off=0,0
    [ -z "$size" ] && size=$(xrandr | awk '/\*/{print $1; exit}')
fi
if [ "$2" = audio ]; then aud="-f pulse -i default -c:a aac"; else aud=""; fi
ffmpeg -y -loglevel error -f x11grab -framerate 30 -video_size "$size" -i "$DISPLAY+$off" $aud \
    -c:v libx264 -preset veryfast -crf 23 -pix_fmt yuv420p "$out" &
echo $! > "$pid"
notify-send -a rec "● grabando" "mismo atajo para detener"
