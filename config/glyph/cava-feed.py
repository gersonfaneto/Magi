#!/usr/bin/env python3
"""GLYPH · alimenta el visualizador del Home: corre cava (8 bandas) y deja el último cuadro
en /dev/shm/glyph-cava-$USER ("v1;v2;…;v8;", 0-100), que conky lee en cada fotograma.
Mientras el Home está tapado por ventanas (lo indica bar-gaps.py) cava se pausa (SIGSTOP):
no captura audio ni gasta CPU hasta que el Home vuelve a verse."""
import os
import select
import signal
import subprocess
import time

USER = os.environ.get("USER", "")
OUT = f"/dev/shm/glyph-cava-{USER}"
VISIBLE = f"/tmp/glyph-home-visible-{USER}"
CONF = os.path.expanduser("~/.config/glyph/cava.conf")


def home_visible():
    try:
        with open(VISIBLE) as f:
            return f.read().strip() != "0"
    except OSError:
        return True


p = subprocess.Popen(["cava", "-p", CONF], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
signal.signal(signal.SIGTERM, lambda *_: (p.kill(), os._exit(0)))
fd = os.open(OUT, os.O_WRONLY | os.O_CREAT, 0o644)
src = p.stdout.fileno()
buf = b""
paused = False
last_check = 0.0
try:
    while p.poll() is None:
        now = time.monotonic()
        if now - last_check >= 0.5:                       # ¿se ve el Home? (2 veces por segundo)
            last_check = now
            vis = home_visible()
            if vis and paused:
                p.send_signal(signal.SIGCONT); paused = False
            elif not vis and not paused:
                p.send_signal(signal.SIGSTOP); paused = True
                os.lseek(fd, 0, os.SEEK_SET); os.ftruncate(fd, 0)   # el visualizador vuelve desde cero
        if paused:
            time.sleep(0.5)
            continue
        r, _, _ = select.select([src], [], [], 0.5)
        if not r:
            continue
        chunk = os.read(src, 4096)
        if not chunk:
            break
        buf += chunk
        if b"\n" in buf:
            lines = buf.split(b"\n")
            buf = lines[-1]
            line = lines[-2]                              # solo el último cuadro completo
            if b";" in line:
                os.lseek(fd, 0, os.SEEK_SET)
                os.write(fd, line + b"\n")
                os.ftruncate(fd, len(line) + 1)
finally:
    if paused:
        p.send_signal(signal.SIGCONT)
    p.kill()
