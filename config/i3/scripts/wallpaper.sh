#!/bin/sh
# GLYPH · fondos. Como "Walls" de Glyph: la imagen se convierte en una matriz de puntos (semitono).
#   wallpaper.sh          pone el fondo guardado (en el modo guardado)
#   wallpaper.sh pick     elegir imagen de ~/Imágenes/Wallpapers con rofi
#   wallpaper.sh mode     alternar puntos ⇄ foto original
#   wallpaper.sh grid     fondo liso: negro con rejilla de puntos (sin imagen)
# Si el fondo elegido es un vídeo (mp4, webm, mkv, mov), se reproduce animado en el monitor principal
# (~/.config/glyph/live-wall.py, decodificado por la tarjeta y en pausa cuando no se ve). Su primer
# cuadro hace de imagen para el otro monitor, la pantalla de bloqueo y la miniatura de Prefs.
dir="$(xdg-user-dir PICTURES 2>/dev/null || echo "$HOME/Imágenes")/Wallpapers"
mkdir -p "$dir"
saved="$HOME/.config/i3/wallpaper"
modef="$HOME/.config/i3/wallpaper-mode"      # dots | photo | grid
cache="${XDG_CACHE_HOME:-$HOME/.cache}/glyph/walls"
mode=$(cat "$modef" 2>/dev/null || echo dots)

case "$1" in
    pick)
        f=$(ls "$dir" | rofi -dmenu -i -p fondos -theme ~/.config/rofi/glyph.rasi) || exit 0
        [ -n "$f" ] && echo "$dir/$f" > "$saved"
        [ "$mode" = grid ] && mode=dots ;;
    mode)
        [ "$mode" = dots ] && mode=photo || mode=dots ;;
    grid)
        mode=grid ;;
esac
echo "$mode" > "$modef"

# rejilla: negro con puntos tenues cada 24 px (como el fondo del Home de Glyph)
grid() {
    out="$cache/grid.png"
    [ -f "$out" ] || magick -size 24x24 xc:black -fill '#1C1C1C' -draw 'circle 12,12 12,13.6' \
        -write mpr:c +delete -size 1920x1080 tile:mpr:c "$out"
    echo "$out"
}

# semitono: cada celda de 12 px es un punto cuyo tamaño y brillo siguen a la imagen.
# Se calcula al doble de tamaño y se reduce para que los puntos queden suaves.
dots() {
    src=$1; name=$(basename "$src"); out="$cache/${name%.*}-dots.png"
    [ -f "$out" ] && [ "$out" -nt "$src" ] && { echo "$out"; return; }
    W=3840; H=2160; cell=24; t=$(mktemp -d)
    # -normalize: estira el contraste de cada imagen (una foto roja u oscura saldría casi negra en gris)
    magick "$src" -resize "${W}x${H}^" -gravity center -extent "${W}x${H}" -colorspace gray -normalize \
        -resize "$((W / cell))x$((H / cell))!" -level 4%,96% -sample "${W}x${H}!" "$t/b.png"
    magick -size "${cell}x${cell}" -define gradient:extent=Minimum radial-gradient:white-black \
        -write mpr:g +delete -size "${W}x${H}" tile:mpr:g "$t/g.png"
    # punto encendido donde gradiente + brillo > 1  (brillo escalado: siempre queda un punto mínimo)
    magick "$t/b.png" -evaluate multiply 0.72 -evaluate add 14% "$t/bs.png"
    magick "$t/g.png" "$t/bs.png" -compose plus -composite -threshold 99.5% "$t/mask.png"
    magick "$t/b.png" -evaluate multiply 0.42 -evaluate add 12% "$t/tone.png"   # tenue: el Home va encima
    magick "$t/mask.png" "$t/tone.png" -compose multiply -composite -resize 1920x1080 "$out"
    rm -rf "$t"
    echo "$out"
}

is_video() { case "$1" in *.mp4|*.MP4|*.webm|*.mkv|*.mov) return 0 ;; esac; return 1; }

# vídeo → H.264 puro 1080p a 30 fps (lo que la GT 710 decodifica sin esfuerzo) + primer cuadro
prepare_video() {
    src=$1; name=$(basename "${src%.*}")
    live="$cache/live-$name.h264"; poster="$cache/$name-poster.png"
    if [ ! -f "$live" ] || [ "$src" -nt "$live" ]; then
        notify-send -a osd "fondo animado" "preparando el vídeo (una sola vez)…"
        nice -n 10 ffmpeg -v error -y -i "$src" -vf "scale=1920:1080:force_original_aspect_ratio=increase,crop=1920:1080,fps=30" \
            -c:v libx264 -preset slow -crf 21 -profile:v high -level 4.1 -pix_fmt yuv420p -g 60 -an \
            -bsf:v h264_mp4toannexb -f h264 "$live.tmp" && mv "$live.tmp" "$live"
    fi
    if [ ! -f "$poster" ] || [ "$src" -nt "$poster" ]; then
        ffmpeg -v error -y -i "$src" -frames:v 1 -vf "scale=1920:1080:force_original_aspect_ratio=increase,crop=1920:1080" "$poster"
    fi
}

mkdir -p "$cache"
w=$(cat "$saved" 2>/dev/null)
glyph-python ~/.config/glyph/live-wall.py stop
if [ -f "$w" ] && is_video "$w"; then
    prepare_video "$w"
    [ "$mode" != grid ] && [ -f "$live" ] && \
        setsid -f glyph-python ~/.config/glyph/live-wall.py "$live" >/dev/null 2>&1 < /dev/null
    w="$poster"                     # el resto (otro monitor, puntos, bloqueo) usa el primer cuadro
fi
if [ "$mode" = grid ] || [ ! -f "$w" ]; then
    feh --no-fehbg --bg-fill "$(grid)"
elif [ "$mode" = dots ]; then
    [ -f "$cache/$(basename "${w%.*}")-dots.png" ] || notify-send -a osd "fondo" "convirtiendo a puntos…"
    feh --no-fehbg --bg-fill "$(dots "$w")"
else
    feh --no-fehbg --bg-fill "$w"
fi
