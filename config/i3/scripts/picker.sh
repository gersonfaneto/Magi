#!/bin/sh
# Cuentagotas: copia el color en hex
c=$(xcolor) || exit 0
printf %s "$c" | xclip -selection clipboard && notify-send -a color "$c" "copiado"
