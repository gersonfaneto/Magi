#!/usr/bin/env python3
"""Espera (hasta N s, por defecto 6) a que haya compositor (picom) en X11. Sale 0 si lo hay, 1 si no.
Conky necesita compositor al arrancar para tener transparencia real; si arranca antes, copia el fondo
de ese momento y al cambiar el fondo de pantalla se ve el viejo (o negro)."""
import ctypes as ct
import sys
import time

x = ct.CDLL("libX11.so.6")
x.XOpenDisplay.restype = ct.c_void_p
x.XOpenDisplay.argtypes = [ct.c_char_p]
x.XInternAtom.restype = ct.c_ulong
x.XInternAtom.argtypes = [ct.c_void_p, ct.c_char_p, ct.c_int]
x.XGetSelectionOwner.restype = ct.c_ulong
x.XGetSelectionOwner.argtypes = [ct.c_void_p, ct.c_ulong]
d = x.XOpenDisplay(None)
atom = x.XInternAtom(d, b"_NET_WM_CM_S0", 0)
end = time.monotonic() + (float(sys.argv[1]) if len(sys.argv) > 1 else 6)
while time.monotonic() < end:
    if x.XGetSelectionOwner(d, atom):
        sys.exit(0)
    time.sleep(0.1)
sys.exit(1)
