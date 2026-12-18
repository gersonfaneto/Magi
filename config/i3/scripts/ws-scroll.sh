#!/bin/sh
# Escritorio anterior/siguiente en la única salida: 1..10. $1 = prev | next
# Lo usan el scroll horizontal del ratón, Super+rueda y la rueda sobre la barra.
n=$(i3-msg -t get_workspaces | jq -r '.[] | select(.focused) | .num')
[ -z "$n" ] && n=1
if [ "$1" = prev ]; then t=$((n - 1)); else t=$((n + 1)); fi
[ "$t" -lt 1 ] && t=1
[ "$t" -gt 10 ] && t=10
[ "$t" -ne "$n" ] && exec i3-msg -q workspace number "$t"
