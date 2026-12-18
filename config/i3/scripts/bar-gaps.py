#!/usr/bin/env python3
"""GLYPH · i3 — margen izquierdo solo en el monitor que tiene la barra vertical.

i3 solo permite gaps por workspace (no por monitor), y un workspace puede acabar en
cualquier monitor. Este script escucha a i3 y, cada vez que un workspace recibe el foco
(o se mueve de monitor), le pone el gap izquierdo según su monitor:
  BAR_OUTPUT → BAR_GAP px (hueco de la barra conky)   ·   resto → OUTER px (el normal)
"""
import os

import i3ipc

# estado de los escritorios para la barra conky (la lee en cada cuadro sin lanzar procesos):
# una línea por escritorio: "num focused visible urgent output"
STATE = f"/tmp/glyph-ws-{os.environ.get('USER', '')}"

BAR_OUTPUT = "eDP-1"
BAR_W = 92     # ancho real de la barra; debe cuadrar con BAR_W en conky/glyph/common.lua
BAR_CLEAR = 4  # aire entre la barra y la primera ventana
BAR_GAP = 86   # hueco de referencia con el gap interior por defecto (10): 92 + 4 - 10
PREFS = os.path.expanduser("~/.config/glyph/prefs.json")
ISLAND_BOTTOM = 6 + 32  # la isla (panels.py: ISLAND_TOP + ISLAND_H) ocupa la parte de arriba de BAR_OUTPUT
ISLAND_CLEAR = 6        # aire entre la isla y las ventanas
DOCK_SPACE = 6 + 56 + 6  # el dock (panels.py: DOCK_BOTTOM + DOCK_H) + aire, abajo de BAR_OUTPUT
TAB_SPACE = 8 + 32        # pestañas propias (panels.py · TabBars) debajo de un grupo en pestañas: margen + barra


def pref(key, default):
    """valor elegido en Prefs (Super+I → WINDOWS)"""
    try:
        import json
        with open(PREFS) as f:
            return int(json.load(f)["windows"][key])
    except Exception:
        return default


def outer():
    return pref("outer", 6)


def want(ws_output):
    # la barra vertical se quitó (todo está en las islas de abajo): margen izquierdo normal en todos
    return outer()
    if ws_output != BAR_OUTPUT:
        return outer()
    # hueco de la barra + aire + el gap exterior elegido. Las ventanas empiezan en
    # "hueco + gap interior", así que se descuenta el interior y nunca baja de lo
    # que ocupa la barra (si no, con gaps pequeños se meterían debajo de ella).
    return max(BAR_GAP - 6 + outer(), BAR_W + BAR_CLEAR - pref("inner", 10))


def want_top(ws_output):
    """arriba: en el monitor de la barra, hueco para la isla; en el resto, el gap normal"""
    if ws_output != BAR_OUTPUT:
        return outer()
    return max(ISLAND_BOTTOM + ISLAND_CLEAR - pref("inner", 10), outer())


def has_bottom_tabs(i3, ws_name):
    """¿el workspace tiene un grupo en pestañas/apilado que llega hasta abajo? (ahí van las pestañas propias)"""
    try:
        node = next(w for w in i3.get_tree().workspaces() if w.name == ws_name)
    except StopIteration:
        return False
    bottom = node.rect.y + node.rect.height - pref("inner", 10)    # el gap interior separa del borde
    for c in node.descendants():
        if c.layout in ("tabbed", "stacked") and c.nodes and c.rect.y + c.rect.height >= bottom - 2:
            return True
    return False


def want_bottom(ws_output, tabs=False):
    extra = TAB_SPACE if tabs else 0
    if ws_output != BAR_OUTPUT:
        return outer() + extra
    return max(DOCK_SPACE - pref("inner", 10), outer()) + extra


def current_gap(i3, ws):
    """(izquierdo, arriba, abajo) actuales del workspace respecto a su monitor"""
    out = next((o for o in i3.get_outputs() if o.name == ws.output), None)
    if out is None:
        return None
    return (ws.rect.x - out.rect.x, ws.rect.y - out.rect.y,
            (out.rect.y + out.rect.height) - (ws.rect.y + ws.rect.height))


def wanted(ws, i3=None):
    tabs = has_bottom_tabs(i3, ws.name) if i3 else False
    return (want(ws.output), want_top(ws.output), want_bottom(ws.output, tabs))


def gap_cmd(ws, i3=None):
    l, t, b = wanted(ws, i3)
    return f"gaps left current set {l}; gaps top current set {t}; gaps bottom current set {b}"


def fix_focused(i3):
    ws = next((w for w in i3.get_workspaces() if w.focused), None)
    if ws and current_gap(i3, ws) != wanted(ws, i3):
        i3.command(gap_cmd(ws, i3))


def fix_all(i3):
    """Al arrancar: corrige los workspaces visibles que estén mal y devuelve el foco."""
    focused = next((w for w in i3.get_workspaces() if w.focused), None)
    bad = [w for w in i3.get_workspaces() if w.visible and current_gap(i3, w) != wanted(w, i3)]
    for w in bad:
        i3.command(f'workspace --no-auto-back-and-forth "{w.name}"; {gap_cmd(w, i3)}')
    if bad and focused:
        i3.command(f'workspace --no-auto-back-and-forth "{focused.name}"')


HOME_VISIBLE = f"/tmp/glyph-home-visible-{os.environ.get('USER', '')}"


def home_visible(i3):
    """1 si el escritorio visible del monitor de la barra no tiene ventanas en mosaico (el Home se ve).
    El Home (conky) y cava dejan de dibujar/escribir con 0, para no gastar CPU tapados."""
    try:
        ws_name = next(w.name for w in i3.get_workspaces() if w.visible and w.output == BAR_OUTPUT)
        ws = next(w for w in i3.get_tree().workspaces() if w.name == ws_name)
        # solo tapan el Home las ventanas en mosaico: las flotantes (la bandeja de iconos, que está fijada
        # en este monitor, o ventanas pequeñas) no cubren el escritorio
        tiled = [l for l in ws.leaves() if l.floating in ("auto_off", "user_off")]
        vis = "0" if tiled else "1"
    except (StopIteration, Exception):
        vis = "1"
    tmp = HOME_VISIBLE + ".tmp"
    with open(tmp, "w") as f:
        f.write(vis)
    os.replace(tmp, HOME_VISIBLE)


def dump(i3):
    lines = [f"{w.num} {str(w.focused).lower()} {str(w.visible).lower()} {str(w.urgent).lower()} {w.output}"
             for w in i3.get_workspaces()]
    tmp = STATE + ".tmp"
    with open(tmp, "w") as f:
        f.write("\n".join(lines) + "\n")
    os.replace(tmp, STATE)
    home_visible(i3)


def on_ws(i3, e):
    if e.change == "reload":              # i3 recargó la config: sus gaps borran el hueco de la barra
        fix_all(i3)
    elif e.change in ("focus", "init", "move"):
        fix_focused(i3)
    dump(i3)


i3 = i3ipc.Connection()
fix_all(i3)
dump(i3)
i3.on(i3ipc.Event.WORKSPACE, on_ws)          # todos los cambios (focus, init, empty, move, urgent…)
i3.on(i3ipc.Event.OUTPUT, lambda c, e: dump(c))
# abrir/cerrar/mover ventanas cambia si el Home se ve
# pasar a pestañas (atajo) o abrir/cerrar/mover ventanas cambia si hace falta el hueco de las pestañas propias
i3.on(i3ipc.Event.BINDING, lambda c, e: fix_focused(c))
i3.on(i3ipc.Event.WINDOW, lambda c, e: fix_focused(c) if e.change in ("new", "close", "move", "floating") else None)
i3.on(i3ipc.Event.WINDOW_NEW, lambda c, e: home_visible(c))
i3.on(i3ipc.Event.WINDOW_CLOSE, lambda c, e: home_visible(c))
i3.on(i3ipc.Event.WINDOW_MOVE, lambda c, e: home_visible(c))
i3.on(i3ipc.Event.WINDOW_FLOATING, lambda c, e: home_visible(c))
# Prefs cambió los gaps ("gaps outer all set" borra el hueco de la barra): rehacerlo
i3.on(i3ipc.Event.TICK, lambda c, e: fix_all(c) if getattr(e, "payload", "") == "glyph-gaps" else None)
i3.main()
