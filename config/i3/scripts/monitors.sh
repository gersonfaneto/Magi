#!/bin/sh
# GLYPH · i3 — layout de monitores.
# La primera salida conectada queda primaria en 0x0 (eDP-1 en el portátil) y las
# demás se colocan a su derecha. Sin salidas conectadas no hace nada.

connected=$(xrandr --query | awk '/ connected/{print $1}')
primary=$(echo "$connected" | head -n1)
[ -z "$primary" ] && exit 0

xrandr --output "$primary" --auto --primary --pos 0x0

# ancho real de la primaria, ya con el modo aplicado
width=$(xrandr --query | awk -v o="$primary" '$1==o {for(i=1;i<=NF;i++) if($i ~ /^[0-9]+x[0-9]+\+/) {split($i,a,"[x+]"); print a[1]; exit}}')
x=${width:-1920}

for out in $connected; do
    [ "$out" = "$primary" ] && continue
    xrandr --output "$out" --auto --pos "${x}x0"
    x=$((x + 1920))
done
