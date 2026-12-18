#!/bin/sh
# Lanzador Glyph: rofi en cuadrícula con pestañas apps · run · windows · calc (Tab cambia). $1 = pestaña inicial
pkill -x rofi && exit 0   # tocar Super otra vez lo cierra

# Apps Flatpak (Slack, etc.): sus accesos están en estas carpetas. La sesión solo las añade al iniciar
# sesión, así que se agregan aquí también (sirve aunque Flatpak se haya instalado con la sesión abierta).
XDG_DATA_DIRS="${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
for d in /var/lib/flatpak/exports/share "$HOME/.local/share/flatpak/exports/share"; do
    case ":$XDG_DATA_DIRS:" in
        *":$d:"*) ;;
        *) [ -d "$d" ] && XDG_DATA_DIRS="$d:$XDG_DATA_DIRS" ;;
    esac
done
export XDG_DATA_DIRS

exec rofi -show "${1:-drun}" -modi "drun,run,window,calc" \
    -display-drun APPS -display-run RUN -display-window WINDOWS -display-calc CALC \
    -calc-command "echo -n '{result}' | xclip -selection clipboard" -no-show-match -no-sort \
    -theme ~/.config/rofi/launcher.rasi
