#!/usr/bin/env python3
"""GLYPH · i3 — redimensionar ventanas con el ratón: Super + clic derecho y arrastrar (como en Hyprland).

i3 solo deja redimensionar ventanas en mosaico arrastrando su borde exacto (2 px dentro del hueco),
casi imposible de atinar. Este script lo lanza el atajo y, mientras el botón derecho siga pulsado,
mueve el borde más cercano al punto donde se agarró la ventana:
  mitad derecha → borde derecho · mitad izquierda → borde izquierdo (igual arriba/abajo).
Sirve para ventanas en mosaico, grupos en pestañas y flotantes.
"""
import ctypes as ct
import time

import i3ipc

BUTTON3 = 1 << 10          # Button3Mask de X11
HZ = 30

x11 = ct.CDLL("libX11.so.6")
x11.XOpenDisplay.restype = ct.c_void_p
x11.XOpenDisplay.argtypes = [ct.c_char_p]
x11.XDefaultRootWindow.restype = ct.c_ulong
x11.XDefaultRootWindow.argtypes = [ct.c_void_p]
x11.XQueryPointer.argtypes = [ct.c_void_p, ct.c_ulong] + [ct.POINTER(ct.c_ulong)] * 2 + \
                             [ct.POINTER(ct.c_int)] * 4 + [ct.POINTER(ct.c_uint)]
dpy = x11.XOpenDisplay(None)
root = x11.XDefaultRootWindow(dpy)


def pointer():
    r, c = ct.c_ulong(), ct.c_ulong()
    rx, ry, wx, wy = ct.c_int(), ct.c_int(), ct.c_int(), ct.c_int()
    mask = ct.c_uint()
    x11.XQueryPointer(dpy, root, ct.byref(r), ct.byref(c), ct.byref(rx), ct.byref(ry),
                      ct.byref(wx), ct.byref(wy), ct.byref(mask))
    return rx.value, ry.value, mask.value


def main():
    i3 = i3ipc.Connection()
    x0, y0, mask = pointer()
    win = i3.get_tree().find_focused()
    if not win or win.type == "workspace":
        return
    # ventana dentro de un grupo de pestañas/apilado: se redimensiona el grupo entero
    target = win
    if target.parent and target.parent.layout in ("tabbed", "stacked"):
        target = target.parent
    r = target.rect
    hdir = "right" if x0 >= r.x + r.width / 2 else "left"
    vdir = "down" if y0 >= r.y + r.height / 2 else "up"
    sel = f'[con_id="{target.id}"]'
    floating = target.type == "floating_con" or target.floating in ("auto_on", "user_on")
    unit = "px" if floating else "ppt"
    # lazo cerrado: en cada momento se compara el tamaño deseado (inicial + lo que se movió el ratón)
    # con el real, y se corrige. En mosaico i3 solo acepta porcentajes enteros y no se sabe de antemano
    # cuántos píxeles mueve cada 1 %: se calibra con la primera respuesta.
    w0, h0 = r.width, r.height
    step = {"h": 1.0 if floating else max(4.0, (target.parent.rect.width if target.parent else w0) / 100),
            "v": 1.0 if floating else max(4.0, (target.parent.rect.height if target.parent else h0) / 100)}

    def current():
        c = i3.get_tree().find_by_id(target.id)
        return (c.rect.width, c.rect.height) if c else (None, None)

    def adjust(axis, diff, direction, before):
        n = int(round(diff / step[axis]))
        if n == 0:
            return
        i3.command(f"{sel} resize {'grow' if n > 0 else 'shrink'} {direction} "
                   + (f"{abs(n)} px" if floating else f"0 px or {abs(n)} ppt"))
        if not floating:                      # calibrar: cuántos px movió realmente cada 1 %
            after = current()[0 if axis == "h" else 1]
            if after is not None and after != before:
                step[axis] = max(2.0, abs(after - before) / abs(n))

    while True:
        x, y, mask = pointer()
        if not mask & BUTTON3:
            break
        cw, ch = current()
        if cw is None:
            break
        want_w = w0 + ((x - x0) if hdir == "right" else (x0 - x))
        want_h = h0 + ((y - y0) if vdir == "down" else (y0 - y))
        if abs(want_w - cw) > step["h"] / 2:
            adjust("h", want_w - cw, hdir, cw)
        if abs(want_h - ch) > step["v"] / 2 and abs(y - y0) > 6:     # sin mover en vertical, no tocar el alto
            adjust("v", want_h - ch, vdir, ch)
        time.sleep(1 / HZ)

if __name__ == "__main__":
    main()
