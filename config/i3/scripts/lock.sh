#!/bin/sh
# GLYPH · pantalla de bloqueo (i3lock-color), a juego con el resto del rice:
#   fondo = tu fondo de pantalla desenfocado y oscurecido + rejilla de puntos sutil (en cada monitor)
#   reloj grande de puntos (Doto) y fecha en Space Grotesk en el monitor principal
#   anillo pequeño abajo: blanco al escribir, rojo si la contraseña es incorrecta
pgrep -x i3lock >/dev/null && exit 0
playerctl -a pause 2>/dev/null

cache="${XDG_CACHE_HOME:-$HOME/.cache}/glyph/walls"
mkdir -p "$cache"
wall=$(cat ~/.config/i3/wallpaper 2>/dev/null)
case "$wall" in       # fondo animado: se usa su primer cuadro
    *.mp4|*.MP4|*.webm|*.mkv|*.mov) n=$(basename "${wall%.*}"); wall="$cache/$n-poster.png" ;;
esac
mode=$(cat ~/.config/i3/wallpaper-mode 2>/dev/null)
# monitores activos: "ancho alto x y" (xrandr) y tamaño total de la pantalla
mons=$(xrandr --listmonitors | awk 'NR>1 {split($3,a,"[/x+]"); print a[1], a[3], a[5], a[6]}')
tot=$(xdpyinfo 2>/dev/null | awk '/dimensions/{print $2}')
[ -z "$tot" ] && tot=$(xrandr | awk '/current/{gsub(",","",$10); print $8"x"$10; exit}')

key=$(printf '%s|%s|%s|%s' "$wall" "$mode" "$mons" "$tot" | md5sum | cut -c1-12)
img="$cache/lock-$key.png"
if [ ! -f "$img" ]; then
    src="$wall"
    [ "$mode" = grid ] || [ ! -f "$src" ] && src=""
    t=$(mktemp -d)
    # un monitor de 1920x1080 (o lo que mida el primero): desenfocado barato (reducir y volver a ampliar), oscuro
    set -- $mons
    mw=${1:-1920}; mh=${2:-1080}
    if [ -n "$src" ]; then
        magick "$src" -resize "${mw}x${mh}^" -gravity center -extent "${mw}x${mh}" \
            -scale 6% -blur 0x2 -resize "${mw}x${mh}!" -modulate 55,80 -fill black -colorize 30% "$t/m.png"
    else
        magick -size "${mw}x${mh}" xc:'#050505' "$t/m.png"
    fi
    # rejilla de puntos (como el estilo Nothing), muy tenue
    magick -size 22x22 xc:none -fill 'rgba(255,255,255,0.06)' -draw 'circle 11,11 11,12.3' "$t/d.png"
    magick "$t/m.png" \( -size "${mw}x${mh}" tile:"$t/d.png" \) -composite "$t/m.png"
    # una copia en cada monitor
    echo "$mons" | while read w h x y; do echo "$t/m.png -geometry +$x+$y -composite"; done > "$t/args"
    # shellcheck disable=SC2046
    magick -size "$tot" xc:black $(cat "$t/args") "$img" 2>/dev/null
    rm -rf "$t"
fi

# reloj en 12 o 24 h según Prefs (Super+I → GENERAL)
if [ "$(jq -r '.shell.clock_24h' ~/.config/glyph/prefs.json 2>/dev/null)" = true ]; then tstr="%H:%M"; else tstr="%-I:%M"; fi
# el reloj y el anillo se dibujan centrados en cada monitor
# las ventanas Glyph (isla, dock, islas, pestañas) flotan por encima de todo: esconderlas mientras dure el bloqueo
glyph-python ~/.config/glyph/panels.py lock 2>/dev/null
touch "/tmp/glyph-locked-$USER"          # el fondo animado se pausa mientras está bloqueado
trap 'rm -f "/tmp/glyph-locked-$USER"; glyph-python ~/.config/glyph/panels.py unlock 2>/dev/null' EXIT INT TERM
i3lock --nofork -i "$img" --screen 0 \
    --clock --indicator --force-clock --radius=24 --ring-width=3 \
    --time-str="$tstr" --date-str="%A %d %B" \
    --time-font="Doto Round" --date-font="Space Grotesk" --greeter-font="Space Grotesk" \
    --layout-font="Space Mono" --verif-font="Space Mono" --wrong-font="Space Mono" \
    --time-size=200 --date-size=20 --greeter-size=13 \
    --time-color=F2F2F2ff --date-color=B4B4B4ff --greeter-color=8C8C8Cff --layout-color=8C8C8Cff \
    --time-pos="x+w/2:y+h/2-30" --date-pos="tx:ty+70" \
    --ind-pos="x+w/2:y+h-150" --greeter-pos="x+w/2:y+h-100" --greeter-text="escribe tu contraseña" \
    --inside-color=0E0E0EB0 --insidever-color=0E0E0EB0 --insidewrong-color=0E0E0EB0 \
    --ring-color=4A4A4Aff --ringver-color=F2F2F2ff --ringwrong-color=D71921ff \
    --keyhl-color=F2F2F2ff --bshl-color=D71921ff --line-color=00000000 --separator-color=00000000 \
    --verif-color=F2F2F2ff --wrong-color=D71921ff --verif-text="" --wrong-text="" --noinput-text="" --lock-text="" \
    --pass-media-keys --pass-volume-keys "$@"
