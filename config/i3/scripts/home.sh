#!/bin/sh
# GLYPH · barra vertical + Home (conky) en el monitor principal.
#   home.sh          cierra la barra y el Home (ya no se usan) · home.sh bar = lanzar la barra a mano
# Los widgets del Home están desactivados para siempre: nunca se lanzan (y si quedara alguno, se cierra).
cfg="$HOME/.config/conky/glyph"
pkill -f "conky -c $cfg/glyph.conf"
for p in $(pgrep -x python3); do grep -q 'cava-feed' /proc/$p/cmdline 2>/dev/null && kill $p; done
pkill -f 'cava -p .*glyph/cava.conf'
# la barra vertical ya no se usa (todo vive en las islas de abajo): sin argumento solo se cierran las de antes
pkill -f "conky -c $cfg/bar.conf"
which=$(echo " ${1:-} " | sed 's/ home / /')
[ -z "$(echo $which)" ] && exit 0
for p in $which; do
    [ "$p" = home ] && f=glyph.conf || f=bar.conf
    pkill -f "conky -c $cfg/$f"
done
sleep 0.5
# esperar al compositor: sin él conky usa transparencia falsa y el fondo se ve viejo/negro al cambiarlo
glyph-python ~/.config/glyph/wait-compositor.py 6
for p in $which; do
    [ "$p" = home ] && f=glyph.conf || f=bar.conf
    conky -c "$cfg/$f" >/dev/null 2>&1     # la config tiene background = true: se va sola a segundo plano
done
# visualizador de audio del Home: cava → /dev/shm (uno solo)
case " $which " in *" home "*)
    for p in $(pgrep -x python3); do grep -q 'cava-feed' /proc/$p/cmdline 2>/dev/null && kill $p; done
    pkill -f 'cava -p .*glyph/cava.conf'
    setsid -f glyph-python ~/.config/glyph/cava-feed.py >/dev/null 2>&1 ;;
esac
# son ventanas override (fuera de i3): se bajan al fondo para que todas las ventanas queden encima
sleep 1.5
for w in $(xdotool search --class '^Conky$'); do xdotool windowlower "$w" 2>/dev/null; done
