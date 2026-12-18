#!/usr/bin/env python3
"""Super+U: saca la ventana enfocada del grupo de pestañas (contenedor tabbed/stacked) en el que está."""
import i3ipc

i3 = i3ipc.Connection()
w = i3.get_tree().find_focused()
p = w.parent if w else None
if p and p.type == "con" and p.layout in ("tabbed", "stacked"):
    # mover hacia el borde del contenedor: al pasar el primer hermano, la ventana sale del grupo
    d = "left" if p.layout == "tabbed" else "up"
    i = [n.id for n in p.nodes].index(w.id)
    i3.command(";".join([f"[con_id={w.id}] move {d}"] * (i + 1)))
