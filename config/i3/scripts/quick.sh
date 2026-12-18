#!/bin/sh
# Ajustes (botón ⚙ del panel Quick): red, audio, fondos, pantallas, apariencia.
# Lo rápido (no molestar, noche, juego, brillo, volumen…) está en el panel Quick: Super+N
pkill -x rofi && exit 0
S=~/.config/i3/scripts
wmode=$(cat ~/.config/i3/wallpaper-mode 2>/dev/null || echo dots)
c=$(printf '%s\n' \
    "󰈀  conexiones de red" \
    "󰕾  dispositivos de audio" \
    "󰸉  fondo · $wmode (alternar puntos/foto)" \
    "󰋩  elegir fondo" \
    "󰝘  fondo liso de puntos" \
    "󰍹  pantallas" \
    "󰏘  ajustes propios de i3" |
    rofi -dmenu -i -p ajustes -theme ~/.config/rofi/glyph.rasi -theme-str 'window {width: 480px;} listview {lines: 7;}')
case "$c" in
    *red)        nm-connection-editor ;;
    *audio)      pavucontrol ;;
    *alternar*)  $S/wallpaper.sh mode ;;
    *elegir*)    $S/wallpaper.sh pick ;;
    *liso*)      $S/wallpaper.sh grid ;;
    *pantallas)  arandr ;;
    *i3)         kitty -e nvim ~/.config/i3/user.conf ;;
esac
