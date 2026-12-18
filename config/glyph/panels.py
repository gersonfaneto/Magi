#!/usr/bin/env python3
"""GLYPH · paneles para i3/X11: Quick, Prefs, atajos, escritorios, isla, dock y sus islas.

  panels.py daemon   arranca el proceso (lo hace session-start.sh); vigila los bordes de la pantalla
  panels.py quick    abre/cierra Quick: ajustes rápidos, sliders, perfiles, música y notificaciones
  panels.py close    cierra el que esté abierto

Un solo proceso (Gtk.Application): las llamadas siguientes se envían al que ya corre, así abren al instante.
Los paneles son ventanas override (fuera de i3) que capturan teclado y ratón como un menú:
Esc o un clic fuera los cierra.
"""
import json
import math
import os
import subprocess
import sys
import threading
import time
import urllib.request

import gi
gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("GdkPixbuf", "2.0")
from gi.repository import Gdk, GdkPixbuf, Gio, GLib, Gtk  # noqa: E402
import cairo  # noqa: E402

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import apply as gp  # noqa: E402  (preferencias: ~/.config/glyph/apply.py)

HOME = os.path.expanduser("~")
SCRIPTS = f"{HOME}/.config/i3/scripts"
CACHE = f"{HOME}/.cache/glyph"
STATE = f"{CACHE}/display.json"            # brillo por software + luz nocturna
BAR_OUTPUT_X = 0                           # el monitor con la barra empieza en x=0 (eDP-1)
BAR_W = 92
_prefs = {"t": 0, "p": None}


def prefs():
    """preferencias de Prefs (Super+I), releídas como mucho cada 2 s"""
    if not _prefs["p"] or time.monotonic() - _prefs["t"] > 2:
        _prefs["p"], _prefs["t"] = gp.load(), time.monotonic()
    return _prefs["p"]


_pp = {"proxy": None}


def power_profile():
    """perfil de energía por D-Bus dentro del proceso (~0.2 ms) en vez de lanzar powerprofilesctl
    (un script de Python que tarda ~130 ms de CPU cada vez)"""
    try:
        if _pp["proxy"] is None:
            _pp["proxy"] = Gio.DBusProxy.new_for_bus_sync(
                Gio.BusType.SYSTEM, Gio.DBusProxyFlags.DO_NOT_LOAD_PROPERTIES | Gio.DBusProxyFlags.DO_NOT_CONNECT_SIGNALS,
                None, "net.hadess.PowerProfiles", "/net/hadess/PowerProfiles", "org.freedesktop.DBus.Properties", None)
        r = _pp["proxy"].call_sync("Get", GLib.Variant("(ss)", ("net.hadess.PowerProfiles", "ActiveProfile")),
                                   Gio.DBusCallFlags.NONE, 500, None)
        return r.unpack()[0]
    except Exception:
        _pp["proxy"] = None
        return sh("powerprofilesctl get")


def clock_text(h24=None):
    """hora según Prefs → GENERAL (reloj del Home y paneles)"""
    if h24 is None:
        h24 = prefs()["shell"]["clock_24h"]
    t = time.localtime()
    return time.strftime("%H:%M", t) if h24 else f"{(t.tm_hour + 11) % 12 + 1}:{t.tm_min:02d}"


def ampm():
    return "" if prefs()["shell"]["clock_24h"] else ("AM" if time.localtime().tm_hour < 12 else "PM")
USER = os.environ.get("USER", "")

C = dict(bg="000000", s1="0E0E0E", s2="1A1A1A", s3="2A2A2A", mute="4A4A4A",
         grey="8C8C8C", fg="F2F2F2", red="D71921")
DOTS, MONO, SANS, SANS_L, SANS_M, ICON = ("Doto Round", "Space Mono", "Space Grotesk",
                                          "Space Grotesk Light", "Space Grotesk Medium",
                                          "JetBrainsMono Nerd Font")


# ── utilidades de dibujo ─────────────────────────────────────────────────────
def col(cr, hexs, a=1.0):
    cr.set_source_rgba(int(hexs[0:2], 16) / 255, int(hexs[2:4], 16) / 255, int(hexs[4:6], 16) / 255, a)


def font(cr, face, size):
    cr.select_font_face(face, cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_NORMAL)
    cr.set_font_size(size)


def width(cr, s, track=0):
    if not track:                                    # sin espaciado extra: una sola medición
        return cr.text_extents(s).x_advance
    return sum(cr.text_extents(ch).x_advance for ch in s) + track * max(len(s) - 1, 0)


def fit(cr, s, maxw, track=0):
    """recorta con «…» para que quepa (búsqueda binaria: pocas mediciones aunque el texto sea largo)"""
    if width(cr, s, track) <= maxw:
        return s
    lo, hi = 0, len(s) - 1
    while lo < hi:
        mid = (lo + hi + 1) // 2
        if width(cr, s[:mid] + "…", track) <= maxw:
            lo = mid
        else:
            hi = mid - 1
    return s[:lo] + "…" if lo else "…"


_tcache = {}


def text(cr, s, x, y, face, size, hexs, a=1.0, track=0, align="l", maxw=None):
    if not s:
        return 0
    font(cr, face, size)
    # medir y recortar cuesta mucho más que dibujar: se recuerda (las animaciones repiten los mismos textos)
    key = (s, face, size, track, int(maxw) if maxw else 0)
    hit = _tcache.get(key)
    if hit is None:
        fs = fit(cr, s, maxw, track) if maxw else s
        hit = (fs, width(cr, fs, track))
        if len(_tcache) > 3000:
            _tcache.clear()
        _tcache[key] = hit
    s, w = hit
    if align == "c":
        x -= w / 2
    elif align == "r":
        x -= w
    col(cr, hexs, a)
    if not track:                                    # de una vez (mucho más rápido que letra por letra)
        cr.move_to(x, y)
        cr.show_text(s)
        return w
    for ch in s:
        cr.move_to(x, y)
        cr.show_text(ch)
        x += cr.text_extents(ch).x_advance + track
    return w


def icon(cr, cp, x, y, size, hexs, a=1.0):
    text(cr, chr(cp), x, y, ICON, size, hexs, a, 0, "c")


def rrect(cr, x, y, w, h, r):
    r = min(r, h / 2, w / 2)
    cr.new_sub_path()
    cr.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    cr.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    cr.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    cr.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
    cr.close_path()


def fill_rrect(cr, x, y, w, h, r, hexs, a=1.0):
    rrect(cr, x, y, w, h, r)
    col(cr, hexs, a)
    cr.fill()


def dot(cr, x, y, r, hexs, a=1.0):
    cr.new_sub_path()
    cr.arc(x, y, r, 0, 2 * math.pi)
    col(cr, hexs, a)
    cr.fill()


def dot_ring(cr, cx, cy, r, n, frac, size=2.4):
    on = round(n * max(0, min(frac, 1)))
    for i in range(n):
        a = -math.pi / 2 + i * 2 * math.pi / n
        lit = i < on
        dot(cr, cx + r * math.cos(a), cy + r * math.sin(a), size if lit else size * 0.7,
            C["fg"] if lit else C["mute"], 1 if lit else 0.6)


def dot_line(cr, x, y, w, n, frac):
    on = round(n * max(0, min(frac, 1)))
    for i in range(n):
        lit = i < on
        dot(cr, x + i * w / (n - 1), y, 2.3 if lit else 1.7, C["fg"] if lit else C["mute"], 1 if lit else 0.7)


def dot_matrix(cr, x, y, values, rows, sp, vmax=100.0):
    """columnas de puntos: cada valor enciende de abajo arriba"""
    for c, v in enumerate(values):
        lit = round(min(v / vmax, 1) * rows) if vmax else 0
        for r in range(rows):
            on = (rows - r) <= lit
            dot(cr, x + c * sp, y + r * sp, 2.2 if on else 1.5, C["fg"] if on else C["s3"])


def dot_disc(cr, cx, cy, r, grid=None, playing=False, t=0.0):
    """portada como disco de puntos (grid = brillos 0..1 de la carátula, o procedural)"""
    step = 6
    n = int(2 * r / step) + 1
    for j in range(n):
        for i in range(n):
            dx, dy = -r + i * step, -r + j * step
            d = math.hypot(dx, dy)
            if d > r:
                continue
            if grid:
                g = len(grid)
                v = grid[min(int((dy + r) / (2 * r) * g), g - 1)][min(int((dx + r) / (2 * r) * g), g - 1)]
            else:
                v = (0.5 + 0.5 * math.sin(d / 8 - t * 2)) if playing else 0.35
                v = v * (1 - d / r) * 0.8 + 0.15
            dot(cr, cx + dx, cy + dy, 0.6 + 1.9 * v, C["fg"], 0.35 + 0.65 * v)


def ctrl_buttons(cr, cx, cy, playing, zones, prefix=""):
    """anterior · play/pausa (rojo) · siguiente; registra zonas clicables"""
    icon(cr, 0xF04AE, cx - 52, cy + 7, 18, C["grey"])
    dot(cr, cx, cy, 22, C["red"])
    icon(cr, 0xF03E4 if playing else 0xF040A, cx, cy + 8, 20, C["fg"])
    icon(cr, 0xF04AD, cx + 52, cy + 7, 18, C["grey"])
    zones.append((cx - 70, cy - 20, cx - 34, cy + 20, ("cmd", "playerctl previous")))
    zones.append((cx - 24, cy - 24, cx + 24, cy + 24, ("cmd", "playerctl play-pause")))
    zones.append((cx + 34, cy - 20, cx + 70, cy + 20, ("cmd", "playerctl next")))


def up(s):
    return s.upper()


# ── sistema ──────────────────────────────────────────────────────────────────
def sh(cmd, timeout=2):
    try:
        r = subprocess.run(cmd, shell=True, capture_output=True, text=True, timeout=timeout,
                           stdin=subprocess.DEVNULL)
        return r.stdout.strip()
    except Exception:
        return ""


def run(cmd):
    subprocess.Popen(cmd, shell=True, start_new_session=True, stdin=subprocess.DEVNULL,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def readf(p, default=""):
    try:
        with open(p) as f:
            return f.read().strip()
    except OSError:
        return default


def load_state():
    return gp.load_display()


def save_state(s):
    gp.save_display(s)


def apply_display(s):
    """brillo por software y luz nocturna con gammastep (one-shot, método randr: X11)"""
    gp.apply_display(s)


WEATHER_ICONS = [
    ({200, 386, 389, 392, 395}, 0xF0593),                                   # tormenta
    ({179, 182, 185, 227, 230, 281, 284, 311, 314, 317, 320, 323, 326, 329, 332, 335,
      338, 350, 362, 365, 368, 371, 374, 377}, 0xF0598),                    # nieve / aguanieve
    ({299, 302, 305, 308, 356, 359}, 0xF0596),                              # lluvia fuerte
    ({176, 263, 266, 293, 296, 353}, 0xF0597),                              # lluvia
    ({143, 248, 260}, 0xF0591),                                             # niebla
    ({119, 122}, 0xF0590),                                                  # nublado
    ({116}, 0xF0595),                                                       # parcialmente nublado
]


def weather_icon(code):
    try:
        code = int(code)
    except (TypeError, ValueError):
        return 0xF0599
    for codes, cp in WEATHER_ICONS:
        if code in codes:
            return cp
    return 0xF0599                                                          # despejado


def clock_minutes(s):
    """'06:50 AM' → minutos desde medianoche"""
    # a mano: strptime("%p") depende del idioma (en español espera "a. m.")
    try:
        hm, ap = s.strip().split()
        h, m = (int(x) for x in hm.split(":"))
        return (h % 12 + (12 if ap.upper() == "PM" else 0)) * 60 + m
    except ValueError:
        return None


class Data:
    """Recoge datos en un hilo aparte (solo mientras hay un panel abierto) para no trabar el dibujo."""

    def __init__(self):
        self.d = {"vol": 0, "mute": False, "mic_mute": False, "dnd": False, "notifs": [], "media": None,
                  "profile": "", "net": {}, "bt": None, "vpn": None, "networking": True, "caffeine": False,
                  "cpu": 0.0, "cores": [], "cpu_t": 0, "mem_used": 0.0, "mem_frac": 0.0, "gpu_t": 0,
                  "gpu_u": None, "procs": [], "ghz": 0.0, "rx": 0.0, "tx": 0.0, "rx_hist": [0.0] * 14,
                  "iface": "", "weather": None, "art": None}
        self.want = set()            # qué grupos pedir: "quick", "deck"
        self.stamp = {}
        self.prev_stat = None
        self.prev_net = None
        self.art_url = None
        self.wake = threading.Event()
        threading.Thread(target=self.loop, daemon=True).start()

    def due(self, key, secs, force):
        now = time.monotonic()
        if force or now - self.stamp.get(key, -1e9) >= secs:
            self.stamp[key] = now
            return True
        return False

    def loop(self):
        while True:
            force = self.wake.is_set()
            self.wake.clear()
            if self.want:
                try:
                    self.collect(force)
                except Exception as e:  # que un fallo puntual no mate el hilo
                    print("glyph-panels:", e, file=sys.stderr)
            self.wake.wait(1.0)

    def poke(self):
        self.wake.set()

    def collect(self, force):
        d = self.d
        if self.due("vol", 1, force):
            d["mute"] = "yes" in sh("pactl get-sink-mute @DEFAULT_SINK@")
            v = sh("pactl get-sink-volume @DEFAULT_SINK@")
            d["vol"] = int(v.split("/")[1].strip().rstrip("%")) if "/" in v else 0
            d["mic_mute"] = "yes" in sh("pactl get-source-mute @DEFAULT_SOURCE@")
        if self.due("media", 1, force):
            self.media()
        if "quick" in self.want:
            if self.due("notifs", 2, force):
                self.notifs()
                d["dnd"] = sh("dunstctl is-paused") == "true"
            if self.due("sys", 3, force):
                d["profile"] = power_profile()
                dev = sh("nmcli -t -f TYPE,STATE,CONNECTION dev")
                net = {}
                for line in dev.splitlines():
                    t, st, con = (line.split(":", 2) + ["", ""])[:3]
                    if t in ("wifi", "ethernet") and st == "connected" and t not in net:
                        net[t] = con
                d["net"] = net
                d["has_wifi"] = "wifi:" in dev
                d["networking"] = sh("nmcli networking") == "enabled"
                d["bt"] = None
                if os.path.isdir("/sys/class/bluetooth") and os.listdir("/sys/class/bluetooth"):
                    d["bt"] = "Powered: yes" in sh("bluetoothctl show")
                vpn = None
                for line in sh("nmcli -t -f NAME,TYPE,ACTIVE con show").splitlines():
                    name, t, act = (line.rsplit(":", 2) + ["", ""])[:3]
                    if t in ("vpn", "wireguard"):
                        vpn = {"name": name, "on": act == "yes"}
                        break
                d["vpn"] = vpn
                d["caffeine"] = os.path.exists(gp.CAFFEINE)
        if "deck" in self.want:
            self.cpu()
            if self.due("mem", 2, force):
                mi = dict(l.split(":", 1) for l in readf("/proc/meminfo").splitlines() if ":" in l)
                tot = int(mi["MemTotal"].split()[0])
                avail = int(mi["MemAvailable"].split()[0])
                d["mem_used"] = (tot - avail) / 1048576
                d["mem_frac"] = (tot - avail) / tot
                d["cpu_t"] = int(readf("/sys/class/hwmon/hwmon1/temp1_input", "0")) // 1000 \
                    if readf("/sys/class/hwmon/hwmon1/name") == "k10temp" else self.cpu_temp()
                mhz = [float(l.split(":")[1]) for l in readf("/proc/cpuinfo").splitlines() if l.startswith("cpu MHz")]
                d["ghz"] = sum(mhz) / len(mhz) / 1000 if mhz else 0
                procs = []
                for line in sh("ps -eo comm,pcpu --sort=-pcpu --no-headers").splitlines()[:6]:
                    parts = line.rsplit(None, 1)
                    if len(parts) == 2 and parts[0] != "ps" and len(procs) < 4:   # ps se mide a sí mismo
                        procs.append((parts[0], float(parts[1].replace(",", "."))))
                d["procs"] = procs
            if self.due("gpu", 3, force):
                out = sh("nvidia-smi --query-gpu=utilization.gpu,temperature.gpu --format=csv,noheader,nounits")
                if "," in out:
                    u, t = [x.strip() for x in out.split(",")[:2]]
                    d["gpu_u"] = int(u) if u.isdigit() else None
                    d["gpu_t"] = int(t) if t.isdigit() else 0
            self.net()
            if self.due("weather", 30, force):
                run(f"{HOME}/.config/conky/glyph/weather.sh")   # refresca la caché si toca (15 min)
                try:
                    with open(f"{CACHE}/weather.json") as f:
                        d["weather"] = json.load(f)
                except (OSError, ValueError):
                    pass

    def cpu_temp(self):
        for h in os.listdir("/sys/class/hwmon"):
            if readf(f"/sys/class/hwmon/{h}/name") in ("k10temp", "coretemp"):
                return int(readf(f"/sys/class/hwmon/{h}/temp1_input", "0")) // 1000
        return 0

    def cpu(self):
        lines = [l.split() for l in readf("/proc/stat").splitlines() if l.startswith("cpu")]
        cur = [(sum(map(int, l[1:])), int(l[4]) + int(l[5])) for l in lines]
        if self.prev_stat and len(self.prev_stat) == len(cur):
            use = []
            for (t1, i1), (t0, i0) in zip(cur, self.prev_stat):
                dt = t1 - t0
                use.append(100 * (1 - (i1 - i0) / dt) if dt else 0)
            self.d["cpu"] = use[0]
            self.d["cores"] = use[1:]
        self.prev_stat = cur

    def net(self):
        route = sh("ip route get 1.1.1.1")
        iface = route.split(" dev ")[1].split()[0] if " dev " in route else ""
        if not iface:
            return
        now = time.monotonic()
        rx = int(readf(f"/sys/class/net/{iface}/statistics/rx_bytes", "0"))
        tx = int(readf(f"/sys/class/net/{iface}/statistics/tx_bytes", "0"))
        if self.prev_net and self.prev_net[0] == iface:
            dt = now - self.prev_net[1]
            if dt > 0.2:
                self.d["rx"] = (rx - self.prev_net[2]) / dt / 1024
                self.d["tx"] = (tx - self.prev_net[3]) / dt / 1024
                self.d["rx_hist"] = (self.d["rx_hist"] + [self.d["rx"]])[-14:]
        self.prev_net = (iface, now, rx, tx)
        self.d["iface"] = iface

    def notifs(self):
        try:
            data = json.loads(sh("dunstctl history"))["data"][0]
        except (ValueError, KeyError, IndexError):
            data = []
        now = time.clock_gettime(time.CLOCK_MONOTONIC) * 1e6
        out = []
        for n in data:
            g = lambda k: n.get(k, {}).get("data", "")  # noqa: E731
            if g("appname") in ("osd",):
                continue
            out.append({"id": g("id"), "app": g("appname"), "summary": g("summary"),
                        "body": g("body"), "age": (now - float(g("timestamp") or now)) / 1e6})
        self.d["notifs"] = out

    def media(self):
        fmt = "{{status}}\t{{playerName}}\t{{title}}\t{{artist}}\t{{position}}\t{{mpris:length}}\t{{mpris:artUrl}}"
        out = sh(f"playerctl metadata --format '{fmt}'")
        p = out.split("\t")
        if len(p) < 7 or not p[0]:
            self.d["media"] = None
            return
        num = lambda s: float(s) if s.replace(".", "", 1).isdigit() else 0.0  # noqa: E731
        self.d["media"] = {"status": p[0], "player": p[1], "title": p[2], "artist": p[3],
                           "pos": num(p[4]) / 1e6, "len": num(p[5]) / 1e6}
        if p[6] != self.art_url:
            self.art_url = p[6]
            self.d["art"] = self.load_art(p[6]) if p[6] else None

    @staticmethod
    def load_art(url, n=16):
        """carátula → rejilla n×n de brillos para dibujarla en puntos"""
        try:
            if url.startswith("file://"):
                pb = GdkPixbuf.Pixbuf.new_from_file_at_scale(urllib.parse.unquote(url[7:]), n, n, False)
            else:
                raw = urllib.request.urlopen(url, timeout=4).read()
                loader = GdkPixbuf.PixbufLoader()
                loader.write(raw)
                loader.close()
                pb = loader.get_pixbuf().scale_simple(n, n, GdkPixbuf.InterpType.BILINEAR)
            px, stride, ch = pb.get_pixels(), pb.get_rowstride(), pb.get_n_channels()
            return [[(0.299 * px[y * stride + x * ch] + 0.587 * px[y * stride + x * ch + 1]
                      + 0.114 * px[y * stride + x * ch + 2]) / 255 for x in range(n)] for y in range(n)]
        except Exception:
            return None


import urllib.parse  # noqa: E402  (load_art)


# ── ventana base ─────────────────────────────────────────────────────────────
class Panel(Gtk.Window):
    W, H = 440, 760
    name = "panel"
    RADIUS, BG_A = 40, 1.0

    def __init__(self, app, data):
        super().__init__(type=Gtk.WindowType.POPUP)
        self.app, self.data = app, data
        with __import__("warnings").catch_warnings():
            __import__("warnings").simplefilter("ignore")
            self.set_wmclass("glyph-panel", "glyph-panel")   # obsoleto en GTK3 pero es lo que ve picom
        self.set_title(f"glyph-{self.name}")
        self.set_app_paintable(True)
        vis = self.get_screen().get_rgba_visual()
        if vis:
            self.set_visual(vis)
        self.area = Gtk.DrawingArea()
        self.area.connect("draw", self.on_draw)
        self.add(self.area)
        self.set_size_request(self.W, self.H)
        # Los clics dentro llegan al área de dibujo (tiene su propia ventana X): ella debe pedirlos.
        # Los de fuera (durante la captura) llegan a la ventana: ahí solo se usan para cerrar.
        mask = (Gdk.EventMask.BUTTON_PRESS_MASK | Gdk.EventMask.BUTTON_RELEASE_MASK
                | Gdk.EventMask.POINTER_MOTION_MASK | Gdk.EventMask.SCROLL_MASK)
        self.area.add_events(mask)
        self.add_events(mask | Gdk.EventMask.KEY_PRESS_MASK)
        for wdg in (self.area, self):
            wdg.connect("button-press-event", self.on_press)
            wdg.connect("button-release-event", self.on_release)
            wdg.connect("motion-notify-event", self.on_motion)
            wdg.connect("scroll-event", self.on_scroll)
        self.connect("key-press-event", self.on_key)
        self.zones = []
        self.drag = None
        self.mouse = (-1, -1)
        self.timer = None
        self.scroll = 0

    # posición: monitor bajo el ratón
    def monitor(self):
        disp = Gdk.Display.get_default()
        _, x, y = disp.get_default_seat().get_pointer().get_position()[0:3]
        return disp.get_monitor_at_point(x, y).get_geometry()

    def place(self, g):
        raise NotImplementedError

    def toggle(self):
        if self.get_visible():
            self.close_panel()
        else:
            self.open_panel()

    def open_panel(self):
        self.app.close_all(except_=self)
        self.data.want.add(self.name)
        self.data.poke()
        self.scroll = 0
        self.resize_for_content()
        g = self.monitor()
        self.move(*self.place(g))
        self.show_all()
        self.present()
        GLib.timeout_add(60, self.grab)
        self.timer = GLib.timeout_add(500, self.tick)

    def grab(self):
        win = self.get_window()
        if win:
            seat = Gdk.Display.get_default().get_default_seat()
            seat.grab(win, Gdk.SeatCapabilities.ALL, True, None, None, None)
        return False

    def close_panel(self):
        if not self.get_visible():
            return
        Gdk.Display.get_default().get_default_seat().ungrab()
        self.data.want.discard(self.name)
        if self.timer:
            GLib.source_remove(self.timer)
            self.timer = None
        self.hide()

    def tick(self):
        self.resize_for_content()
        self.area.queue_draw()
        return True

    def resize_for_content(self):
        pass

    # eventos
    def hit(self, x, y):
        for z in reversed(self.zones):
            if z[0] <= x <= z[2] and z[1] <= y <= z[3]:
                return z
        return None

    def pos(self, e):
        """coordenadas del evento relativas al panel (sirve para clics dentro y fuera)"""
        win = self.get_window()
        if win is None:
            return e.x, e.y
        ox, oy = win.get_origin()[1:3]
        return e.x_root - ox, e.y_root - oy

    def on_press(self, w, e):
        a = self.get_allocation()
        e.x, e.y = self.pos(e)
        if not (0 <= e.x <= a.width and 0 <= e.y <= a.height):
            self.close_panel()          # clic fuera = cerrar (como un menú)
            return True
        z = self.hit(e.x, e.y)
        if not z:
            return True
        act = z[4]
        if act[0] == "slider":
            self.drag = z
            self.slide(z, e.x)
        elif e.button == 3 and len(act) > 2:
            self.do(act[2])
        elif e.button == 1:
            self.do(act)
        return True

    def on_release(self, w, e):
        if self.drag:
            self.slide(self.drag, self.pos(e)[0], final=True)
        self.drag = None
        return True

    def on_motion(self, w, e):
        self.mouse = self.pos(e)
        if self.drag:
            self.slide(self.drag, self.mouse[0])
        self.area.queue_draw()
        return True

    def on_scroll(self, w, e):
        z = self.hit(*self.pos(e))
        dy = -1 if e.direction == Gdk.ScrollDirection.UP else 1 if e.direction == Gdk.ScrollDirection.DOWN else 0
        if z and z[4][0] == "slider" and dy:
            self.nudge(z[4][1], -dy * 5)
        elif dy:
            self.scroll = max(0, self.scroll + dy)
            self.area.queue_draw()
        return True

    def on_key(self, w, e):
        if e.keyval == Gdk.KEY_Escape:
            self.close_panel()
        return True

    def do(self, act):
        kind = act[0]
        if kind == "cmd":
            run(act[1])
        elif kind == "open":            # lanzar una app: cerrar antes para soltar el teclado
            self.close_panel()
            run(act[1])
        elif kind == "fn":
            act[1]()
        self.data.poke()
        GLib.timeout_add(250, lambda: (self.area.queue_draw(), False)[1])

    def slide(self, z, x, final=False):
        x1, _, x2, _, act = z
        v = max(0, min(100, round((x - x1) / (x2 - x1) * 100)))
        self.set_slider(act[1], v, final)
        self.area.queue_draw()

    def set_slider(self, key, v, final):
        pass

    def nudge(self, key, dv):
        pass

    def hovered(self, x1, y1, x2, y2):
        mx, my = self.mouse
        return x1 <= mx <= x2 and y1 <= my <= y2

    def on_draw(self, w, cr):
        cr.set_operator(cairo.OPERATOR_SOURCE)
        cr.set_source_rgba(0, 0, 0, 0)
        cr.paint()
        cr.set_operator(cairo.OPERATOR_OVER)
        self.zones = []
        a = self.get_allocation()
        rrect(cr, 0.5, 0.5, a.width - 1, a.height - 1, self.RADIUS)
        col(cr, C["s1"], self.BG_A)
        cr.fill_preserve()
        col(cr, C["s2"])
        cr.set_line_width(1)
        cr.stroke()
        self.paint(cr, a.width, a.height)
        return True

    def paint(self, cr, w, h):
        pass


# ── Quick ────────────────────────────────────────────────────────────────────
class Quick(Panel):
    """centro de control: sale de la isla de estado (abajo a la derecha), con el mismo estilo que las islas"""
    W, H = 400, 600
    name = "quick"
    RADIUS, BG_A = 26, 0.92
    TOP = 470          # donde empiezan las notificaciones
    NOTE_H, NOTE_GAP = 62, 8

    def __init__(self, app, data):
        super().__init__(app, data)
        self.disp = load_state()
        self.last_apply = 0

    def anchor(self, g):
        """(derecha, abajo, alto máximo): encima de la isla de estado, alineado con su borde derecho"""
        st = getattr(self.app, "status", None)
        if st is not None and st.pos and st.get_visible():
            right, bottom = st.pos[0] + st.W, st.pos[1] - 10
        else:
            right, bottom = g.x + g.width - 16, g.y + g.height - 16
        top = g.y + ISLAND_TOP + ISLAND_H + 10
        return right, bottom, bottom - top

    def place(self, g):
        right, bottom, _ = self.anchor(g)
        return right - self.W, bottom - self.H

    def bar_monitor(self):
        return Gdk.Display.get_default().get_monitor_at_point(BAR_OUTPUT_X + 1, 1).get_geometry()

    def monitor(self):
        return self.bar_monitor()                    # siempre en el monitor de las islas

    def resize_for_content(self):
        n = len(self.data.d["notifs"])
        g = self.bar_monitor()
        _, _, maxh = self.anchor(g)
        h = int(min(maxh, self.TOP + 40 + max(n, 1) * (self.NOTE_H + self.NOTE_GAP) + 12))
        if h != self.H:
            self.H = h
            self.set_size_request(self.W, h)
            self.resize(self.W, h)
            if self.get_visible():
                self.move(*self.place(g))            # anclado abajo: crece hacia arriba

    # sliders
    def set_slider(self, key, v, final):
        now = time.monotonic()
        if key == "vol":
            self.data.d["vol"] = v
            if final or now - self.last_apply > 0.06:
                run(f"pactl set-sink-mute @DEFAULT_SINK@ 0; pactl set-sink-volume @DEFAULT_SINK@ {v}%")
                self.last_apply = now
        elif key == "bri":
            self.disp["brightness"] = max(30, v) / 100
            if final or now - self.last_apply > 0.12:
                apply_display(self.disp)
                save_state(self.disp)
                self.last_apply = now

    def nudge(self, key, dv):
        if key == "vol":
            self.set_slider("vol", max(0, min(100, self.data.d["vol"] + dv)), True)
        else:
            self.set_slider("bri", max(30, min(100, round(self.disp["brightness"] * 100) + dv)), True)
        self.area.queue_draw()

    def toggle_night(self):
        self.disp["night"] = not self.disp["night"]
        apply_display(self.disp)
        save_state(self.disp)

    def paint(self, cr, W, H):
        d = self.data.d
        P = 20
        z = self.zones
        sw = W - 2 * P
        # cabecera: título, ajustes, apagar (la hora ya está en la isla de arriba)
        text(cr, "Centro de control", P + 2, 40, SANS_M, 15, C["fg"])
        for cx, cp, act in ((W - P - 58, 0xF0493, ("open", f"{SCRIPTS}/quick.sh")),
                            (W - P - 16, 0xF0425, ("open", f"{SCRIPTS}/power.sh"))):
            h = self.hovered(cx - 16, 18, cx + 16, 50)
            dot(cr, cx, 34, 16, C["s3"] if h else C["s2"])
            icon(cr, cp, cx, 39.5, 14, C["fg"])
            z.append((cx - 16, 18, cx + 16, 50, act))

        # tarjetas: red y bluetooth
        tw = (sw - 10) / 2
        net = d["net"]
        if not d["networking"]:
            ntitle, nsub, non, ncp = "Red", "APAGADA", False, 0xF0202
        elif "wifi" in net:
            ntitle, nsub, non, ncp = "Wi-Fi", net["wifi"], True, 0xF05A9
        elif "ethernet" in net:
            ntitle, nsub, non, ncp = "Ethernet", net["ethernet"], True, 0xF0200
        else:
            ntitle, nsub, non, ncp = "Red", "SIN CONEXIÓN", False, 0xF0202
        bt = d["bt"]
        tiles = [(P, ntitle, nsub, non, ncp, ("open", "nm-connection-editor")),
                 (P + tw + 10, "Bluetooth", "NO DISPONIBLE" if bt is None else ("ON" if bt else "OFF"), bool(bt),
                  0xF00AF if bt is not False else 0xF00B2,
                  ("cmd", f"bluetoothctl power {'off' if bt else 'on'}", ("open", "blueman-manager"))
                  if bt is not None else ("cmd", "true"))]
        for x, title, sub, on, cp, act in tiles:
            y = 66
            hv = self.hovered(x, y, x + tw, y + 60)
            fill_rrect(cr, x, y, tw, 60, 20, C["fg"] if on else (C["s3"] if hv else C["s2"]))
            dot(cr, x + 30, y + 30, 19, C["bg"] if on else C["s3"])
            icon(cr, cp, x + 30, y + 36, 16, C["fg"])
            fg = C["bg"] if on else C["fg"]
            text(cr, title, x + 58, y + 28, SANS_M, 13.5, fg, 1, 0, "l", tw - 70)
            text(cr, up(sub), x + 58, y + 45, MONO, 7.5, fg if on else C["grey"], 0.7 if on else 1, 0.6, "l", tw - 66)
            z.append((x, y, x + tw, y + 60, act))

        # interruptores redondos
        game = os.path.exists(f"/tmp/glyph-game-{USER}")
        rec = os.path.exists(f"/tmp/glyph-rec-{USER}.pid")
        vpn = d["vpn"]
        toggles = [
            ("NO MOLESTAR", 0xF009B, d["dnd"], ("cmd", "dunstctl set-paused toggle")),
            ("NOCHE", 0xF0594, self.disp["night"], ("fn", self.toggle_night)),
            ("AVIÓN", 0xF001D, not d["networking"],
             ("cmd", f"nmcli networking {'on' if not d['networking'] else 'off'}")),
            ("CAFEÍNA", 0xF0176, d["caffeine"], ("cmd", f"glyph-python {gp.CFG}/apply.py caffeine")),
            ("MICRO", 0xF036D if d["mic_mute"] else 0xF036C, d["mic_mute"], ("cmd", f"{SCRIPTS}/osd.sh mic mute")),
            ("GRABAR", 0xF044A, rec, ("cmd", f"{SCRIPTS}/record.sh full")),
            ("VPN", 0xF099D if vpn else 0xF0498, bool(vpn and vpn["on"]),
             ("cmd", f"nmcli con {'down' if vpn['on'] else 'up'} id '{vpn['name']}'") if vpn
             else ("open", "nm-connection-editor")),
            ("JUEGO", 0xF02B4, game, ("cmd", f"{SCRIPTS}/game.sh")),
        ]
        cw = sw / 4
        for i, (label, cp, on, act) in enumerate(toggles):
            cx = P + cw * (i % 4) + cw / 2
            cy = 172 + (i // 4) * 80
            h = self.hovered(cx - 22, cy - 22, cx + 22, cy + 22)
            red = on and label == "GRABAR"
            dot(cr, cx, cy, 22, C["red"] if red else C["fg"] if on else (C["s3"] if h else C["s2"]))
            icon(cr, cp, cx, cy + 6, 16, C["fg"] if red else C["bg"] if on else C["fg"])
            text(cr, label, cx, cy + 38, MONO, 7.5, C["fg"] if on else C["grey"], 1, 1.2, "c")
            z.append((cx - 26, cy - 26, cx + 26, cy + 26, act))

        # sliders: brillo y volumen
        sliders = [("bri", 0xF05A8, round(self.disp["brightness"] * 100), False, 312),
                   ("vol", 0xF075F if d["mute"] else 0xF057E, d["vol"], d["mute"], 360)]
        for key, cp, v, muted, y in sliders:
            fill_rrect(cr, P, y, sw, 40, 20, C["s2"])
            fw = max(40, sw * min(v, 100) / 100)
            fill_rrect(cr, P, y, fw, 40, 20, C["mute"] if muted else C["fg"])
            icon(cr, cp, P + 21, y + 26, 15, C["bg"] if not muted else C["fg"])
            for k in range(12):                                   # resto del carril en puntos
                px = P + fw + 12 + k * (sw - fw - 52) / 11
                if px < P + sw - 40 and sw - fw > 70:
                    dot(cr, px, y + 20, 1.3, C["mute"])
            text(cr, str(v), P + sw - 18, y + 24.5, MONO, 10, C["grey"] if fw < sw - 44 else C["bg"], 1, 0, "r")
            z.append((P, y, P + sw, y + 40, ("slider", key)))
            if key == "vol":
                z.append((P, y, P + 44, y + 40, ("cmd", "pactl set-sink-mute @DEFAULT_SINK@ toggle")))

        # perfiles de energía
        y = 410
        fill_rrect(cr, P, y, sw, 40, 20, C["s2"])
        profs = [("power-saver", "ECO", 1), ("balanced", "BAL", 2), ("performance", "MAX", 3)]
        pw = sw / 3
        for i, (pid, label, bars) in enumerate(profs):
            x = P + i * pw
            on = d["profile"] == pid
            if on:
                fill_rrect(cr, x + 4, y + 4, pw - 8, 32, 16, C["fg"])
            fg = C["bg"] if on else C["grey"]
            bx = x + pw / 2 - 26
            for b_ in range(4):                                    # barritas de nivel
                bh = 4 + b_ * 3
                fill_rrect(cr, bx + b_ * 5, y + 27 - bh, 3, bh, 1.5, fg, 1 if b_ < bars + 1 else 0.3)
            text(cr, label, x + pw / 2 + 2, y + 25, MONO, 9, fg, 1, 2)
            z.append((x, y, x + pw, y + 40, ("cmd", f"powerprofilesctl set {pid}")))

        # notificaciones
        y = self.TOP
        ns = d["notifs"]
        text(cr, f"NOTIFICACIONES  ·  {len(ns)}", P + 2, y + 18, MONO, 8.5, C["grey"], 1, 2)
        if ns:
            h = self.hovered(W - P - 110, y, W - P, y + 26)
            text(cr, "BORRAR TODO", W - P - 2, y + 18, MONO, 8.5, C["red"] if h else C["fg"], 1, 2, "r")
            z.append((W - P - 120, y, W - P, y + 28, ("cmd", "dunstctl history-clear")))
        y += 34
        NH, NG = self.NOTE_H, self.NOTE_GAP
        if not ns:
            fill_rrect(cr, P, y, sw, NH, 20, C["s2"], 0.6)
            text(cr, "Todo tranquilo.", P + 20, y + NH / 2 + 5, SANS, 13, C["grey"])
            return
        fits = max(1, int((H - y - 8) // (NH + NG)))
        self.scroll = min(self.scroll, max(0, len(ns) - fits))
        for n in ns[self.scroll:self.scroll + fits]:
            h = self.hovered(P, y, P + sw, y + NH)
            fill_rrect(cr, P, y, sw, NH, 20, C["s3"] if h else C["s2"])
            hay = (n["app"] or "").lower()
            gl = next((c for k, c in Dock.GLYPHS if k in hay), None)
            dot(cr, P + 31, y + NH / 2, 17, C["s1"])
            if gl or not n["app"]:
                icon(cr, gl or 0xF009A, P + 31, y + NH / 2 + 6, 15, C["fg"])
            else:
                text(cr, up(n["app"][:1]), P + 31, y + NH / 2 + 5.5, SANS_M, 14, C["fg"], 1, 0, "c")
            age = n["age"]
            ages = "AHORA" if age < 60 else f"{int(age // 60)} MIN" if age < 3600 else \
                f"{int(age // 3600)} H" if age < 86400 else f"{int(age // 86400)} D"
            text(cr, up(n["app"] or "aviso"), P + 60, y + 24, MONO, 8, C["grey"], 1, 1.6, "l", sw - 140)
            text(cr, ages, P + sw - 16, y + 24, MONO, 8, C["mute"], 1, 1.2, "r")
            body = n["summary"] if not n["body"] else f"{n['summary']} — {n['body']}"
            text(cr, body.replace("\n", " "), P + 60, y + 44, SANS, 12.5, C["fg"], 1, 0, "l", sw - (90 if h else 76))
            if h:
                icon(cr, 0xF0156, P + sw - 20, y + 49, 13, C["grey"])   # × al pasar
            z.append((P, y, P + sw, y + NH, ("cmd", f"dunstctl history-rm {n['id']}")))
            y += NH + NG
        if len(ns) > fits:
            text(cr, f"+{len(ns) - fits - self.scroll} MÁS  ·  RUEDA PARA VER", W / 2, H - 8, MONO, 7.5, C["mute"], 1, 2, "c")


# ── Deck ─────────────────────────────────────────────────────────────────────
class Deck(Panel):
    W, H = 1440, 300
    name = "deck"
    # columnas: (clave en Prefs → DECK, x donde empieza en el diseño original, ancho)
    SECTIONS = [("clock", 0, 312), ("weather", 312, 266), ("system", 578, 388), ("net", 966, 200), ("media", 1166, 274)]

    def enabled(self):
        on = [s for s in self.SECTIONS if prefs()["deck"].get(s[0], True)]
        return on or self.SECTIONS[:1]

    def resize_for_content(self):
        w = sum(s[2] for s in self.enabled())
        if w != self.W:
            self.W = w
            self.set_size_request(w, self.H)
            self.resize(w, self.H)

    def place(self, g):
        left = BAR_W if g.x == BAR_OUTPUT_X else 0
        return int(g.x + left + (g.width - left - self.W) / 2), g.y + g.height - self.H - 16

    def divider(self, cr, x):
        for y in range(40, self.H - 36, 9):
            dot(cr, x, y, 1.1, C["mute"])

    def paint(self, cr, W, H):
        d = self.data.d
        now = time.localtime()
        wj = d["weather"] or {}
        ctx = {"d": d, "now": now, "cur": (wj.get("current_condition") or [{}])[0], "days": wj.get("weather") or []}
        ctx["astro"] = (ctx["days"][0].get("astronomy") or [{}])[0] if ctx["days"] else {}
        x = 0
        on = self.enabled()
        for i, (key, x0, w) in enumerate(on):
            n = len(self.zones)
            cr.save()
            cr.translate(x - x0, 0)            # cada columna se dibuja en su sitio original y se desplaza
            getattr(self, "sec_" + key)(cr, ctx)
            cr.restore()
            dx = x - x0                        # las zonas clicables también se desplazan
            self.zones[n:] = [(a + dx, b, c + dx, e, act) for a, b, c, e, act in self.zones[n:]]
            x += w
            if i < len(on) - 1:
                self.divider(cr, x)

    def sec_clock(self, cr, ctx):
        d, now, astro = ctx["d"], ctx["now"], ctx["astro"]
        # 1 · reloj, fecha, luz del día
        x = 36
        text(cr, up(time.strftime("%A", now)), x, 50, MONO, 11, C["grey"], 1, 3)
        text(cr, clock_text(), x - 4, 128, DOTS, 66, C["fg"], 1, 3)
        text(cr, up(time.strftime("%d %B", now)) + f"  ·  SEMANA {int(time.strftime('%V', now))}",
             x, 166, MONO, 11, C["grey"], 1, 2.5)
        sr, ss = clock_minutes(astro.get("sunrise", "")), clock_minutes(astro.get("sunset", ""))
        mins = now.tm_hour * 60 + now.tm_min
        frac = (mins - sr) / (ss - sr) if sr is not None and ss and ss > sr else mins / 1440
        dot_line(cr, x, 206, 250, 26, frac)
        if sr is not None:
            icon(cr, 0xF059C, x + 8, 246, 15, C["grey"])
            text(cr, f"{sr // 60:02d}:{sr % 60:02d}", x + 24, 244, MONO, 11, C["fg"], 1, 1)
            icon(cr, 0xF059B, x + 186, 246, 15, C["grey"])
            text(cr, f"{ss // 60:02d}:{ss % 60:02d}", x + 202, 244, MONO, 11, C["fg"], 1, 1)

    def sec_weather(self, cr, ctx):
        cur, days = ctx["cur"], ctx["days"]
        # 2 · clima y pronóstico
        x = 336
        if cur:
            desc = (cur.get("lang_es") or [{}])[0].get("value", "")
            text(cr, up(desc), x, 50, MONO, 11, C["grey"], 1, 2.5, "l", 230)
            icon(cr, weather_icon(cur.get("weatherCode")), x + 24, 122, 40, C["fg"])
            text(cr, f"{cur.get('temp_C', '--')}°", x + 60, 124, DOTS, 54, C["fg"], 1, 2)
            wind = round(int(cur.get("windspeedKmph", 0) or 0) / 3.6)
            text(cr, f"SENSACIÓN {cur.get('FeelsLikeC', '--')}°  ·  {wind} M/S", x, 160, MONO, 10, C["grey"], 1, 2)
            for i, dd in enumerate(days[:3]):
                cx = x + 30 + i * 80
                name = "HOY" if i == 0 else up(time.strftime("%a", time.strptime(dd["date"], "%Y-%m-%d")).replace(".", ""))[:3]
                text(cr, name, cx, 204, MONO, 9, C["grey"], 1, 1.5, "c")
                code = (dd.get("hourly") or [{}] * 5)[min(4, len(dd.get("hourly", [])) - 1)].get("weatherCode")
                icon(cr, weather_icon(code), cx, 236, 20, C["fg"])
                text(cr, f"{dd.get('maxtempC', '--')}°", cx, 264, MONO, 11, C["fg"], 1, 0, "c")
                text(cr, f"{dd.get('mintempC', '--')}°", cx, 282, MONO, 10, C["grey"], 1, 0, "c")
        else:
            text(cr, "SIN DATOS DEL CLIMA", x, 50, MONO, 11, C["grey"], 1, 2.5)

    def sec_system(self, cr, ctx):
        d = ctx["d"]
        # 3 · sistema: anillos, procesos, núcleos
        rings = [(d["cpu"] / 100, f"{round(d['cpu'])}", f"CPU  ·  {d['cpu_t']}°"),
                 (d["mem_frac"], f"{round(d['mem_frac'] * 100)}", f"MEM  ·  {d['mem_used']:.1f}G".replace(".", ",")),
                 ((d["gpu_u"] / 100) if d["gpu_u"] is not None else d["gpu_t"] / 100,
                  f"{d['gpu_u'] if d['gpu_u'] is not None else d['gpu_t']}", f"GPU  ·  {d['gpu_t']}°")]
        for i, (frac, val, label) in enumerate(rings):
            cx = 650 + i * 120
            dot_ring(cr, cx, 96, 44, 36, frac, 2.3)
            text(cr, val, cx, 108, DOTS, 30, C["fg"], 1, 1, "c")
            text(cr, label, cx, 166, MONO, 9, C["grey"], 1, 1.5, "c")
        text(cr, "PROCESOS", 604, 206, MONO, 9, C["grey"], 1, 2.5)
        for i, (name, pct) in enumerate(d["procs"]):
            y = 228 + i * 20
            text(cr, up(name), 604, y, MONO, 10, C["fg"], 1, 1, "l", 100)
            text(cr, f"{pct:.0f}%", 744, y, MONO, 9, C["grey"], 1, 0, "r")
            for k in range(6):
                lit = k < round(min(pct, 100) / 100 * 6 + 0.49) and pct > 0.5
                dot(cr, 756 + k * 7, y - 4, 2 if lit else 1.4, C["fg"] if lit else C["mute"])
        text(cr, f"NÚCLEOS  ·  {d['ghz']:.1f} GHZ".replace(".", ","), 818, 206, MONO, 9, C["grey"], 1, 2)
        cores = d["cores"][:12]
        dot_matrix(cr, 822, 222, cores, 6, 10.5)

    def sec_net(self, cr, ctx):
        d = ctx["d"]
        # 4 · red
        x = 990
        text(cr, f"RED  ·  {up(d['iface'])}", x, 50, MONO, 11, C["grey"], 1, 2.5, "l", 150)
        for i, (cp, v) in enumerate(((0xF0045, d["rx"]), (0xF005D, d["tx"]))):
            y = 112 + i * 56
            icon(cr, cp, x + 8, y - 6, 16, C["fg"])
            val = f"{v:.0f}" if v < 1000 else f"{v / 1024:.1f}".replace(".", ",")
            text(cr, val, x + 26, y, DOTS, 36, C["fg"], 1, 2)
            text(cr, "KB/S" if v < 1000 else "MB/S", x + 32 + width(cr, val, 2) + 6, y - 6, MONO, 9, C["grey"], 1, 1.5)
        peak = max(max(d["rx_hist"]), 64)
        dot_matrix(cr, x + 4, 210, d["rx_hist"], 7, 10.5, peak)

    def sec_media(self, cr, ctx):
        d, z = ctx["d"], self.zones
        # 5 · música
        x = 1190
        m = d["media"]
        if not m:
            text(cr, "NADA SONANDO", x, 50, MONO, 11, C["grey"], 1, 2.5)
            dot_disc(cr, x + 46, 116, 42, None, False)
            text(cr, "Silencio.", x + 104, 112, SANS_M, 17, C["fg"])
            text(cr, "abre algo para escuchar", x + 104, 134, SANS, 12, C["grey"], 1, 0, "l", 130)
            dot_line(cr, x, 196, 214, 22, 0)
            return
        playing = m["status"] == "Playing"
        text(cr, up(m["player"]), x, 50, MONO, 11, C["grey"], 1, 2.5, "l", 214)
        dot_disc(cr, x + 46, 116, 42, d["art"], playing, time.time())
        text(cr, m["title"] or "Sin título", x + 102, 108, SANS_M, 16, C["fg"], 1, 0, "l", 120)
        text(cr, m["artist"], x + 102, 130, SANS, 12, C["grey"], 1, 0, "l", 120)
        frac = m["pos"] / m["len"] if m["len"] else 0
        dot_line(cr, x, 192, 214, 22, frac)
        fmt = lambda s: f"{int(s // 60)}:{int(s % 60):02d}"  # noqa: E731
        text(cr, fmt(m["pos"]), x, 216, MONO, 10, C["grey"], 1, 1)
        if m["len"]:
            text(cr, fmt(m["len"]), x + 214, 216, MONO, 10, C["grey"], 1, 1, "r")
        ctrl_buttons(cr, x + 107, 256, playing, z)


# ── Prefs ────────────────────────────────────────────────────────────────────
class Prefs(Panel):
    """Ajustes a pantalla completa (Super+I): secciones en letras de puntos a la izquierda, controles a la derecha."""
    name = "prefs"
    SECTIONS = [("look", "ASPECTO"), ("windows", "VENTANAS"),
                ("display", "PANTALLA"), ("power", "ENERGÍA"), ("input", "ENTRADA"), ("idle", "REPOSO"),
                ("shell", "GENERAL")]

    def __init__(self, app, data):
        super().__init__(app, data)
        self.sel = 5                        # empieza en REPOSO (sin secciones HOME ni DECK: ya no existen)
        self.p = gp.load()
        self.disp = load_state()
        self.ranges = {}                    # clave de slider → (mín, máx, al cambiar, al soltar)
        self.thumb = (None, None)
        self.last_live = 0

    # ventana: todo el monitor
    def resize_for_content(self):
        g = self.monitor()
        if (self.W, self.H) != (g.width, g.height):
            self.W, self.H = g.width, g.height
            self.set_size_request(self.W, self.H)
            self.resize(self.W, self.H)

    def place(self, g):
        return g.x, g.y

    def open_panel(self):
        self.p = gp.load()
        self.disp = load_state()
        self.data.want.add("quick")          # para el perfil de energía actual
        super().open_panel()

    def close_panel(self):
        self.data.want.discard("quick")
        super().close_panel()

    def on_key(self, w, e):
        k = e.keyval
        if k == Gdk.KEY_Escape:
            self.close_panel()
        elif k in (Gdk.KEY_Up, Gdk.KEY_k):
            self.sel = (self.sel - 1) % len(self.SECTIONS)
        elif k in (Gdk.KEY_Down, Gdk.KEY_j, Gdk.KEY_Tab):
            self.sel = (self.sel + 1) % len(self.SECTIONS)
        self.area.queue_draw()
        return True

    def on_draw(self, w, cr):
        cr.set_operator(cairo.OPERATOR_SOURCE)
        cr.set_source_rgba(0, 0, 0, 0.965)
        cr.paint()
        cr.set_operator(cairo.OPERATOR_OVER)
        self.zones = []
        self.ranges = {}
        a = self.get_allocation()
        self.paint(cr, a.width, a.height)
        return True

    # ── guardar y aplicar ────────────────────────────────────────────────
    def set(self, sec, key, val, apply_fn=None):
        self.p[sec][key] = val
        gp.save(self.p)
        _prefs["p"] = None                  # que Deck/edges lo relean ya
        if apply_fn:
            apply_fn()
        self.area.queue_draw()

    def set_slider(self, key, v, final):
        lo, hi, live, done = self.ranges.get(key, (0, 100, None, None))
        val = lo + (hi - lo) * v / 100
        if live:
            live(val)
        now = time.monotonic()
        if done and (final or now - self.last_live > 0.15):
            done(val, final)
            self.last_live = now

    def nudge(self, key, dv):
        lo, hi, live, done = self.ranges.get(key, (0, 100, None, None))
        cur = self.slider_value(key)
        if cur is None:
            return
        self.set_slider(key, max(0, min(100, (cur - lo) / (hi - lo) * 100 + dv)), True)
        self.area.queue_draw()

    def slider_value(self, key):
        sec, k = key.split(".", 1)
        if sec == "disp":
            return self.disp[k] * 100 if k == "brightness" else self.disp[k]
        return self.p[sec][k]

    # ── controles ────────────────────────────────────────────────────────
    def label(self, cr, s, x, y, hexs=None):
        text(cr, s, x, y, MONO, 10, hexs or C["grey"], 1, 2.5)

    def switch(self, cr, x, y, label, on, fn, w=300):
        h = self.hovered(x, y, x + w, y + 60)
        fill_rrect(cr, x, y, w, 60, 30, C["s3"] if h else C["s2"])
        dot(cr, x + 30, y + 30, 22, C["fg"] if on else C["s3"])
        dot(cr, x + 30, y + 30, 5, C["bg"] if on else C["mute"])
        text(cr, label, x + 66, y + 35, MONO, 10, C["fg"] if on else C["grey"], 1, 2, "l", w - 80)
        self.zones.append((x, y, x + w, y + 60, ("fn", fn)))

    def seg(self, cr, x, y, options, cur, fn, segw=150):
        w = segw * len(options) + 8
        fill_rrect(cr, x, y, w, 60, 30, C["s2"])
        for i, (val, lab) in enumerate(options):
            sx = x + 4 + i * segw
            on = val == cur
            if on:
                fill_rrect(cr, sx, y + 4, segw, 52, 26, C["fg"])
            elif self.hovered(sx, y, sx + segw, y + 60):
                fill_rrect(cr, sx, y + 4, segw, 52, 26, C["s3"])
            text(cr, lab, sx + segw / 2, y + 35, MONO, 10, C["bg"] if on else C["grey"], 1, 2, "c", segw - 16)
            self.zones.append((sx, y, sx + segw, y + 60, ("fn", lambda v=val: fn(v))))

    def slider(self, cr, x, y, w, key, val, lo, hi, shown, live, done):
        """carril de puntos con relleno blanco; arrastrar o rueda. live: al mover · done(v, final): aplicar"""
        frac = max(0, min(1, (val - lo) / (hi - lo)))
        fill_rrect(cr, x, y, w, 54, 27, C["s2"])
        fw = max(54, w * frac)
        fill_rrect(cr, x, y, fw, 54, 27, C["fg"])
        for k in range(16):
            px = x + fw + 14 + k * (w - fw - 70) / 15
            if w - fw > 90 and px < x + w - 56:
                dot(cr, px, y + 27, 1.4, C["mute"])
        text(cr, shown, x + w - 22, y + 33, MONO, 11, C["bg"] if fw > w - 60 else C["grey"], 1, 0, "r")
        self.ranges[key] = (lo, hi, live, done)
        self.zones.append((x, y, x + w, y + 54, ("slider", key)))

    def button(self, cr, x, y, label, act, w=220):
        h = self.hovered(x, y, x + w, y + 54)
        fill_rrect(cr, x, y, w, 54, 27, C["s3"] if h else C["s2"])
        text(cr, label, x + w / 2, y + 32, MONO, 10, C["fg"], 1, 2, "c", w - 20)
        self.zones.append((x, y, x + w, y + 54, act))

    # ── pintar ───────────────────────────────────────────────────────────
    def paint(self, cr, W, H):
        # lista de secciones
        x0 = int(W * 0.075)
        heights = [104 if i == self.sel else 66 for i in range(len(self.SECTIONS))]
        y = (H - sum(heights)) / 2 + 30
        for i, (key, name) in enumerate(self.SECTIONS):
            hgt = heights[i]
            if i == self.sel:
                dot(cr, x0 + 14, y + hgt / 2 - 6, 14, C["red"])
                text(cr, name, x0 + 54, y + hgt - 26, DOTS, 76, C["fg"], 1, 4)
            else:
                hv = self.hovered(x0, y, x0 + 420, y + hgt)
                text(cr, name, x0, y + hgt - 16, DOTS, 44, C["grey"] if hv else "3C3C3C", 1, 3)
            self.zones.append((x0, y, x0 + 480, y + hgt, ("fn", lambda i=i: setattr(self, "sel", i))))
            y += hgt
        text(cr, "↑↓  SECCIÓN        CLIC · ARRASTRA PARA CAMBIAR        ESC  CERRAR",
             x0, H - 70, MONO, 10, C["grey"], 1, 2.5)
        # contenido de la sección elegida
        cx, cy = int(W * 0.42), int(H * 0.29)
        getattr(self, "sec_" + self.SECTIONS[self.sel][0])(cr, cx, cy, W - cx - int(W * 0.07))

    # HOME ─ qué muestra el escritorio: widgets en cuadrícula (3 columnas, hasta 3 filas)
    HOME_WIDGETS = [("system", "SISTEMA", 3), ("cat", "GATO", 1), ("player", "MÚSICA", 2), ("cava", "VISUALIZADOR", 1),
                    ("volume", "VOLUMEN", 1), ("ram", "RAM", 1), ("cpu", "CPU", 1), ("gpu", "GPU", 1),
                    ("disk", "DISCO", 1), ("weather", "CLIMA", 1), ("calendar", "CALENDARIO", 1)]

    def toggle_widget(self, wid):
        cur = list(self.p["home"]["widgets"])
        if wid in cur:
            cur.remove(wid)
        else:
            cur.append(wid)
        order = [w[0] for w in self.HOME_WIDGETS]          # siempre en el orden de la lista
        self.set("home", "widgets", sorted(cur, key=order.index))

    def sec_home(self, cr, x, y, w):
        P = self.p["home"]
        self.label(cr, "HOME  ·  EL ESCRITORIO DEL MONITOR PRINCIPAL", x, y)
        self.switch(cr, x, y + 26, "MOSTRAR HOME", P["show"], lambda: self.set("home", "show", not P["show"]), 300)
        self.label(cr, "WIDGETS  ·  SE ACOMODAN SOLOS EN 3 COLUMNAS (SISTEMA OCUPA 3, MÚSICA 2)", x, y + 128)
        for i, (wid, lab, span) in enumerate(self.HOME_WIDGETS):
            self.switch(cr, x + (i % 3) * 250, y + 152 + (i // 3) * 72, lab, wid in P["widgets"],
                        lambda wid=wid: self.toggle_widget(wid), 236)
        # vista previa de la cuadrícula
        px, py, cell = x, y + 460, 34
        self.label(cr, "VISTA PREVIA", px, py - 12)
        r = c = 0
        spans = {w[0]: (w[1], w[2]) for w in self.HOME_WIDGETS}
        for wid in P["widgets"]:
            lab, span = spans.get(wid, (wid, 1))
            if c + span > 3:
                r, c = r + 1, 0
            if r > 2:
                break
            bx, by = px + c * (cell + 6), py + r * (cell + 6)
            bw = span * cell + (span - 1) * 6
            if span == 1 and wid not in ("cat", "calendar"):
                dot(cr, bx + cell / 2, by + cell / 2, cell / 2, C["s3"])
            else:
                fill_rrect(cr, bx, by, bw, cell, 8, C["s3"])
            text(cr, lab[:3], bx + bw / 2, by + cell / 2 + 4, MONO, 8, C["grey"], 1, 1, "c")
            c += span

    # DECK ─ columnas del tablero de abajo
    def sec_deck(self, cr, x, y, w):
        P = self.p["deck"]
        self.label(cr, "DECK  ·  COLUMNAS DEL TABLERO DE ABAJO  ·  SUPER + ESPACIO", x, y)
        items = [("clock", "RELOJ Y DÍA"), ("weather", "CLIMA"), ("system", "SISTEMA"), ("net", "RED"), ("media", "MÚSICA")]
        for i, (k, lab) in enumerate(items):
            self.switch(cr, x + (i % 2) * 330, y + 30 + (i // 2) * 76, lab, P[k],
                        lambda k=k: self.set("deck", k, not self.p["deck"][k]))
        self.button(cr, x, y + 290, "PROBAR EL DECK",
                    ("fn", lambda: (self.close_panel(), self.app.panels["deck"].open_panel())))

    # ASPECTO ─ fondo y animaciones
    def wallpapers(self):
        d = sh("xdg-user-dir PICTURES") or f"{HOME}/Imágenes"
        d += "/Wallpapers"
        try:
            return d, sorted(f for f in os.listdir(d)
                             if f.lower().endswith((".jpg", ".jpeg", ".png", ".webp", ".mp4", ".webm", ".mkv", ".mov")))
        except OSError:
            return d, []

    def set_wall(self, path=None, mode=None):
        if path:
            with open(f"{HOME}/.config/i3/wallpaper", "w") as f:
                f.write(path + "\n")
        if mode:
            with open(f"{HOME}/.config/i3/wallpaper-mode", "w") as f:
                f.write(mode + "\n")
        run(f"{SCRIPTS}/wallpaper.sh")
        self.area.queue_draw()

    def sec_look(self, cr, x, y, w):
        mode = readf(f"{HOME}/.config/i3/wallpaper-mode", "dots") or "dots"
        cur = readf(f"{HOME}/.config/i3/wallpaper")
        d, files = self.wallpapers()
        self.label(cr, "FONDO DE PANTALLA", x, y)
        self.seg(cr, x, y + 26, [("dots", "PUNTOS"), ("photo", "FOTO"), ("grid", "REJILLA")], mode,
                 lambda v: self.set_wall(mode=v))
        # miniatura del fondo actual
        tw, th = 384, 216
        ty = y + 116
        if self.thumb[0] != cur:
            img = cur
            if cur.lower().endswith((".mp4", ".webm", ".mkv", ".mov")):     # vídeo: su primer cuadro
                img = f"{CACHE}/walls/{os.path.splitext(os.path.basename(cur))[0]}-poster.png"
            try:
                self.thumb = (cur, GdkPixbuf.Pixbuf.new_from_file_at_scale(img, tw, th, False))
            except Exception:
                self.thumb = (cur, None)
        cr.save()
        rrect(cr, x, ty, tw, th, 24)
        cr.clip()
        if self.thumb[1]:
            Gdk.cairo_set_source_pixbuf(cr, self.thumb[1], x, ty)
            cr.paint()
        else:
            col(cr, C["s2"])
            cr.paint()
        cr.restore()
        name = os.path.basename(cur) if cur else "SIN FONDO"
        if cur.lower().endswith((".mp4", ".webm", ".mkv", ".mov")):
            name = "▶  " + name                                              # animado
        text(cr, name, x, ty + th + 30, SANS, 13, C["fg"], 1, 0, "l", tw)
        if files:
            i = files.index(os.path.basename(cur)) if os.path.basename(cur) in files else -1
            prev_f = f"{d}/{files[(i - 1) % len(files)]}"
            next_f = f"{d}/{files[(i + 1) % len(files)]}"
            text(cr, f"{(i + 1) if i >= 0 else '-'} / {len(files)}", x + tw, ty + th + 30, MONO, 10, C["grey"], 1, 1, "r")
            self.button(cr, x + tw + 24, ty + 40, "◀  ANTERIOR", ("fn", lambda: self.set_wall(path=prev_f)), 200)
            self.button(cr, x + tw + 24, ty + 110, "SIGUIENTE  ▶", ("fn", lambda: self.set_wall(path=next_f)), 200)
        self.label(cr, "LA PRIMERA VEZ, CONVERTIR A PUNTOS TARDA UNOS SEGUNDOS", x, ty + th + 60, C["mute"])
        L = self.p["look"]
        self.switch(cr, x, ty + th + 90, "ANIMACIONES DE VENTANAS", L["animations"],
                    lambda: self.set("look", "animations", not L["animations"], lambda: gp.apply_look(self.p)), 384)

    # VENTANAS ─ gaps, borde, autotiling
    def sec_windows(self, cr, x, y, w):
        P = self.p["windows"]
        sw = min(w, 640)

        def mk(key, lo, hi):
            live = lambda v: P.__setitem__(key, int(round(v)))  # noqa: E731

            def done(v, final):
                if final:
                    P[key] = int(round(v))
                    gp.save(self.p)
                    gp.apply_windows(self.p)
            return live, done
        rows = [("inner", "ESPACIO ENTRE VENTANAS", 0, 30), ("outer", "MARGEN CON EL BORDE DE LA PANTALLA", 0, 30),
                ("border", "GROSOR DEL BORDE", 0, 6)]
        for i, (k, lab, lo, hi) in enumerate(rows):
            yy = y + i * 104
            self.label(cr, lab, x, yy)
            live, done = mk(k, lo, hi)
            self.slider(cr, x, yy + 22, sw, f"windows.{k}", P[k], lo, hi, f"{P[k]} PX", live, done)
        self.switch(cr, x, y + 330, "AUTOTILING  ·  ALTERNAR DIVISIÓN AUTOMÁTICA", P["autotiling"],
                    lambda: self.set("windows", "autotiling", not P["autotiling"], lambda: gp.apply_windows(self.p)), sw)
        self.label(cr, "SE APLICA AL SOLTAR EL DESLIZADOR", x, y + 430, C["mute"])

    # PANTALLA ─ brillo, luz nocturna, monitores
    def sec_display(self, cr, x, y, w):
        D = self.disp
        sw = min(w, 640)

        def save_apply(v=None, final=True):
            save_state(D)
            apply_display(D)
        self.label(cr, "BRILLO  ·  POR SOFTWARE (TUS MONITORES NO TIENEN CONTROL DE BRILLO)", x, y)
        self.slider(cr, x, y + 22, sw, "disp.brightness", D["brightness"] * 100, 30, 100,
                    f"{round(D['brightness'] * 100)}", lambda v: D.__setitem__("brightness", round(v) / 100), save_apply)
        self.switch(cr, x, y + 110, "LUZ NOCTURNA", D["night"],
                    lambda: (D.__setitem__("night", not D["night"]), save_apply(), self.area.queue_draw()), 300)
        self.label(cr, "TEMPERATURA DE LA LUZ NOCTURNA", x, y + 212)
        self.slider(cr, x, y + 234, sw, "disp.temp", D["temp"], 2500, 6000, f"{D['temp']} K",
                    lambda v: D.__setitem__("temp", int(round(v / 100) * 100)),
                    lambda v, final: save_apply() if D["night"] else save_state(D))
        self.button(cr, x, y + 330, "POSICIÓN DE MONITORES", ("open", "arandr"), 300)
        self.label(cr, "eDP-1 (PRINCIPAL, CON LA BARRA)", x, y + 420, C["mute"])

    # ENERGÍA ─ perfil
    def sec_power(self, cr, x, y, w):
        prof = self.data.d.get("profile") or power_profile()
        self.label(cr, "PERFIL DE ENERGÍA  ·  POWER-PROFILES-DAEMON", x, y)
        self.seg(cr, x, y + 26, [("power-saver", "AHORRO"), ("balanced", "EQUILIBRADO"), ("performance", "RENDIMIENTO")],
                 prof, lambda v: (run(f"powerprofilesctl set {v}"), self.data.d.__setitem__("profile", v)), 190)
        info = {"power-saver": "menos consumo y calor; el procesador va más lento",
                "balanced": "el punto medio: rápido cuando hace falta, frugal en reposo",
                "performance": "el procesador siempre a tope; más consumo y ventiladores"}
        text(cr, info.get(prof, ""), x, y + 130, SANS, 15, C["grey"])
        up_s = float(readf("/proc/uptime", "0").split()[0])
        self.label(cr, "ENCENDIDO", x, y + 210)
        text(cr, f"{int(up_s // 3600)}:{int(up_s % 3600 // 60):02d}", x - 4, y + 290, DOTS, 72, C["fg"], 1, 4)
        self.label(cr, "SUSPENDER POR INACTIVIDAD: EN REPOSO  ·  APAGAR: SUPER + ESC", x, y + 340, C["mute"])

    # ENTRADA ─ teclado y ratón
    def sec_input(self, cr, x, y, w):
        P = self.p["input"]
        sw = min(w, 640)

        def done(key, cast):
            def f(v, final):
                if final:
                    P[key] = cast(v)
                    gp.save(self.p)
                    gp.apply_input(self.p)
            return f
        self.label(cr, "DISTRIBUCIÓN DEL TECLADO  ·  LA PRIMERA ES LA PRINCIPAL  ·  ALT + SHIFT CAMBIA", x, y)
        self.seg(cr, x, y + 26, [("br", "BRASIL"), ("us", "INGLÉS")], P["layout"],
                 lambda v: self.set("input", "layout", v, lambda: gp.apply_input(self.p)), 230)
        self.label(cr, "VELOCIDAD DEL RATÓN", x, y + 120)
        self.slider(cr, x, y + 142, sw, "input.mouse_speed", P["mouse_speed"], -1, 1, f"{P['mouse_speed']:+.2f}",
                    lambda v: P.__setitem__("mouse_speed", round(v, 2)), done("mouse_speed", lambda v: round(v, 2)))
        self.switch(cr, x, y + 222, "SCROLL NATURAL (COMO EN EL MÓVIL)", P["natural"],
                    lambda: self.set("input", "natural", not P["natural"], lambda: gp.apply_input(self.p)), sw)
        self.label(cr, "TECLA MANTENIDA: RETARDO ANTES DE REPETIR", x, y + 320)
        self.slider(cr, x, y + 342, sw, "input.repeat_delay", P["repeat_delay"], 150, 800, f"{P['repeat_delay']} MS",
                    lambda v: P.__setitem__("repeat_delay", int(round(v / 10) * 10)),
                    done("repeat_delay", lambda v: int(round(v / 10) * 10)))
        self.label(cr, "TECLA MANTENIDA: REPETICIONES POR SEGUNDO", x, y + 430)
        self.slider(cr, x, y + 452, sw, "input.repeat_rate", P["repeat_rate"], 10, 60, f"{P['repeat_rate']} /S",
                    lambda v: P.__setitem__("repeat_rate", int(round(v))), done("repeat_rate", lambda v: int(round(v))))

    # REPOSO ─ línea de tiempo con marcas arrastrables
    def sec_idle(self, cr, x, y, w):
        P = self.p["idle"]
        tw = min(w, 1180)
        ax = y + 360                           # eje de puntos
        never = 61                             # posición "NUNCA" al final

        def pos(m):                            # minuto → x
            return x + (min(m, never) / never) * tw

        def mval(k):
            return P[k] if P[k] else never
        self.label(cr, "REPOSO  ·  MINUTOS SIN USAR EL EQUIPO", x, y)
        marks = [("lock", "BLOQUEAR", y + 40), ("off", "APAGAR PANTALLA", y + 140), ("suspend", "SUSPENDER", y + 240)]
        for k, lab, my in marks:
            m = mval(k)
            px = pos(m)
            col(cr, C["mute"])
            cr.rectangle(px - 0.5, my, 1, ax - my - 12)
            cr.fill()
            text(cr, "∞" if m >= never else str(m), px + 14, my + 44, DOTS if m < never else SANS_L, 44, C["fg"], 1, 2)
            text(cr, lab, px + 14, my + 70, MONO, 10, C["grey"], 1, 2)

            def live(v, k=k):
                mm = int(round(v))
                P[k] = 0 if mm >= never else max(1, mm)

            def done(v, final, k=k):
                live(v, k)
                if final:
                    gp.save(self.p)
                    gp.apply_idle(self.p)
            # la marca se arrastra en su propia franja horizontal (toda la línea de tiempo)
            self.ranges[f"idle.{k}"] = (0, never, live, done)
            self.zones.append((x - 10, my - 6, x + tw + 10, my + 80, ("slider", f"idle.{k}")))
        # eje: cada punto coloreado según el estado en ese minuto
        lock, off, sus = mval("lock"), mval("off"), mval("suspend")
        for m in range(0, never):
            if m >= sus:
                c, a = C["s3"], 1
            elif m >= off:
                c, a = C["mute"], 1
            elif m >= lock:
                c, a = C["grey"], 1
            else:
                c, a = C["fg"], 1
            dot(cr, pos(m), ax, 3 if m < lock else 2.6, c, a)
        cr.new_sub_path()
        cr.arc(pos(never), ax, 7, 0, 2 * math.pi)
        col(cr, C["grey"])
        cr.set_line_width(1.5)
        cr.stroke()
        for m in (0, 15, 30, 45):
            text(cr, str(m), pos(m), ax + 38, MONO, 10, C["grey"], 1, 1, "c")
        text(cr, "NUNCA", pos(never), ax + 38, MONO, 10, C["grey"], 1, 1, "c")
        lx = x
        for lab, c in (("DESPIERTO", C["fg"]), ("BLOQUEADO", C["grey"]), ("PANTALLA APAGADA", C["mute"]), ("SUSPENDIDO", C["s3"])):
            dot(cr, lx + 5, ax + 104, 5, c)
            lx += 24 + text(cr, lab, lx + 18, ax + 108, MONO, 10, C["grey"], 1, 2) + 30
        caf = os.path.exists(gp.CAFFEINE)
        self.switch(cr, x, ax + 150, "CAFEÍNA  ·  NO BLOQUEAR NI APAGAR NADA", caf,
                    lambda: (gp.toggle_caffeine(), self.area.queue_draw()), 470)

    # GENERAL ─ relojes, bordes, tecla Super
    def sec_shell(self, cr, x, y, w):
        S_ = self.p["shell"]
        self.label(cr, "RELOJ DE LA BARRA LATERAL", x, y)
        self.seg(cr, x, y + 26, [(False, "12 HORAS"), (True, "24 HORAS")], S_["bar_24h"],
                 lambda v: self.set("shell", "bar_24h", v))
        self.label(cr, "RELOJ DEL HOME, QUICK Y DECK", x, y + 120)
        self.seg(cr, x, y + 146, [(False, "12 HORAS"), (True, "24 HORAS")], S_["clock_24h"],
                 lambda v: self.set("shell", "clock_24h", v))
        self.switch(cr, x, y + 250, "ABRIR QUICK Y DECK DESDE LOS BORDES DE LA PANTALLA", S_["edges"],
                    lambda: self.set("shell", "edges", not S_["edges"]), 560)
        self.switch(cr, x, y + 326, "TOCAR SUPER ABRE EL LANZADOR", S_["super_tap"],
                    lambda: self.set("shell", "super_tap", not S_["super_tap"], lambda: gp.apply_input(self.p)), 560)
        self.label(cr, "ATAJOS: SUPER+N QUICK · SUPER+ESPACIO DECK · SUPER+I AJUSTES · SUPER+ESC APAGAR", x, y + 430, C["mute"])


# ── Atajos (Super+H) ─────────────────────────────────────────────────────────
import re as _re  # noqa: E402
import unicodedata as _ud  # noqa: E402

KEY_NAMES = {
    "Mod4": "Super", "$mod": "Super", "Mod1": "Alt", "$alt": "Alt", "Ctrl": "Ctrl", "Control": "Ctrl",
    "Shift": "Shift", "Return": "Enter", "space": "Espacio", "Escape": "Esc", "period": ".", "comma": ",",
    "minus": "−", "equal": "=", "backslash": "\\", "Left": "←", "Right": "→", "Up": "↑", "Down": "↓",
    "Print": "ImprPant", "Delete": "Supr", "Tab": "Tab", "button4": "Rueda ↑", "button5": "Rueda ↓",
    "button6": "Scroll ←", "button7": "Scroll →", "button3": "Clic derecho + arrastrar", "XF86AudioRaiseVolume": "Vol +", "XF86AudioLowerVolume": "Vol −",
    "XF86AudioMute": "Silencio", "XF86AudioMicMute": "Micro", "XF86MonBrightnessUp": "Brillo +",
    "XF86MonBrightnessDown": "Brillo −", "XF86AudioPlay": "Play", "XF86AudioNext": "Siguiente",
    "XF86AudioPrev": "Anterior",
}

# (fragmento del comando, descripción) — el primero que coincida gana
KEY_DESC = [
    ("mouse-resize.py", "Redimensionar la ventana (mueve el borde más cercano)"),
    ("panels prefs", "Prefs: todos los ajustes"), ("panels quick", "Quick: notificaciones y ajustes rápidos"),
    ("panels deck", "Deck: tablero de abajo"), ("panels keys", "Esta pantalla de atajos"),
    ("panels spaces", "Escritorios: ver apps y moverlas arrastrando"),
    ("audiorelay-toggle", "AudioRelay: mostrar / esconder (audio al teléfono)"),
    ("panels launcher", "Lanzador de apps (toque de Super)"), ("launcher.sh drun", "Lanzador de apps"), ("launcher.sh window", "Cambiar entre ventanas abiertas"),
    ("clipmenu", "Historial del portapapeles"), ("-modi emoji", "Emojis y símbolos"),
    ("wallpaper.sh pick", "Elegir fondo de pantalla"), ("wallpaper.sh mode", "Fondo: alternar puntos / foto"),
    ("flameshot gui", "Captura de pantalla (área, editar)"), ("record.sh full audio", "Grabar pantalla con audio · otra vez = detener"),
    ("record.sh area", "Grabar un área · otra vez = detener"), ("record.sh full", "Grabar pantalla · otra vez = detener"),
    ("picker.sh", "Cuentagotas: copia el color en hex"), ("lock.sh", "Bloquear pantalla"),
    ("power.sh", "Menú de apagado"), ("systemctl suspend", "Suspender"),
    ("exec $term", "Terminal"), ("exec kitty", "Terminal"), ("$browser", "Navegador"), ("$files", "Archivos"),
    ("xkill", "Forzar cierre: clic en la ventana"), ("kill", "Cerrar ventana"),
    ("fullscreen toggle", "Pantalla completa"), ("floating toggle", "Ventana flotante / en mosaico"),
    ("sticky toggle", "Fijar ventana en todos los escritorios"), ("move position center", "Centrar ventana flotante"),
    ('mode "resize"', "Modo redimensionar (flechas · Enter/Esc sale)"), ('mode "default"', "Salir del modo"),
    ("layout toggle tabbed", "Agrupar en pestañas / volver a mosaico"), ("layout toggle stacking", "Agrupar apiladas / volver a mosaico"),
    ("focus next sibling", "Siguiente pestaña del grupo"), ("focus prev sibling", "Pestaña anterior del grupo"),
    ("ungroup.sh", "Sacar la ventana del grupo"), ("split h", "La próxima ventana se abre al lado"),
    ("split v", "La próxima ventana se abre debajo"),
    ("move container to workspace prev", "Llevar ventana al escritorio anterior"),
    ("move container to workspace next", "Llevar ventana al escritorio siguiente"),
    ("ws-scroll.sh prev", "Escritorio anterior (en este monitor)"), ("ws-scroll.sh next", "Escritorio siguiente (en este monitor)"),
    ("workspace prev", "Escritorio anterior"), ("workspace next", "Escritorio siguiente"),
    ("scratchpad show", "Mostrar / ocultar el escritorio especial"), ("move scratchpad", "Mandar ventana al escritorio especial"),
    ("scratch.sh btop", "Monitor del sistema (btop)"), ("scratch.sh spotify", "Spotify"),
    ("osd.sh vol up", "Subir volumen"), ("osd.sh vol down", "Bajar volumen"), ("osd.sh vol mute", "Silenciar"),
    ("osd.sh mic mute", "Silenciar micrófono"), ("osd.sh bri up", "Subir brillo"), ("osd.sh bri down", "Bajar brillo"),
    ("playerctl play-pause", "Música: reproducir / pausar"), ("playerctl next", "Música: siguiente"),
    ("playerctl previous", "Música: anterior"), ("pavucontrol", "Control de volumen"),
    ("game.sh", "Modo juego"), ("history-pop", "Recuperar la última notificación"),
    ("reload; restart", "Recargar i3 y el tema"),
    ("resize shrink width", "Más estrecha"), ("resize grow width", "Más ancha"),
    ("resize shrink height", "Más baja"), ("resize grow height", "Más alta"),
    ("move left", "Mover ventana ←"), ("move right", "Mover ventana →"), ("move up", "Mover ventana ↑"), ("move down", "Mover ventana ↓"),
    ("focus left", "Foco a la ventana ←"), ("focus right", "Foco a la ventana →"), ("focus up", "Foco a la ventana ↑"),
    ("focus down", "Foco a la ventana ↓"),
]

# atajos que no están en i3 (los dan xcape, el teclado, el ratón y la barra)
EXTRA_KEYS = [
    ("Ratón, barra y teclado", [
        (["Tocar Super"], "Lanzador de apps (soltar sin pulsar otra tecla)"),
        (["Alt", "Shift"], "Cambiar idioma del teclado"),
        (["Super", "arrastrar"], "Mover ventana flotante con el ratón"),
        (["Ratón al borde derecho"], "Abrir Quick"),
        (["Isla estado: campana"], "Quick · clic derecho: no molestar"), (["Isla estado: volumen"], "Silenciar · rueda: volumen"),
        (["Isla escritorios: clic / rueda"], "Cambiar de escritorio"),
    ]),
]


def _plain(s):
    return "".join(c for c in _ud.normalize("NFD", s.lower()) if _ud.category(c) != "Mn")


def read_i3_bindings():
    """lee ~/.config/i3/config (y sus include) y devuelve [(sección, [(teclas, descripción), …]), …]"""
    path = f"{HOME}/.config/i3/config"
    try:
        lines = open(path).read().splitlines()
    except OSError:
        return []
    for inc in _re.findall(r"^include\s+(\S+)", "\n".join(lines), _re.M):
        try:
            lines += open(os.path.expanduser(inc)).read().splitlines()
        except OSError:
            pass
    var = {}
    for l in lines:
        m = _re.match(r"\s*set\s+(\$\w+)\s+(.+)", l)
        if m:
            var[m.group(1)] = m.group(2).strip().strip('"')
    sections, cur, mode = [], None, None
    for l in lines:
        h = _re.match(r"#\s*──\s*(.+?)\s*─", l)
        if h:
            cur = (h.group(1), [])
            sections.append(cur)
            continue
        m = _re.match(r'\s*mode\s+"(\w+)"\s*{', l)
        if m:
            mode = m.group(1)
            continue
        if mode and l.strip() == "}":
            mode = None
            continue
        b = _re.match(r"\s*bindsym\s+((?:--\S+\s+)*)(\S+)\s+(.+)", l)
        if not b or cur is None:
            continue
        combo, cmd = b.group(2), b.group(3)
        if combo == "$mod+F12":                       # lo envía xcape al tocar Super: se muestra aparte
            continue
        keys = [KEY_NAMES.get(k, k.upper() if len(k) == 1 else k) for k in combo.split("+")]
        cmd_v = cmd
        for k, v in var.items():
            cmd_v = cmd_v.replace(k, v)
        desc = next((d for frag, d in KEY_DESC if frag in cmd or frag in cmd_v), None)
        if desc is None:
            ws = _re.search(r"(move container to )?workspace number (\S+)", cmd_v)
            if ws:
                desc = ("Llevar ventana al escritorio " if ws.group(1) else "Ir al escritorio ") + ws.group(2).strip('"')
            else:
                desc = _re.sub(r"exec\s+(--no-startup-id\s+)?", "", cmd_v)[:60]
        if mode:
            desc = f"[modo {mode}] {desc}"
        cur[1].append((keys, desc))
    # agrupar Super+1…0 y Super+Alt+1…0 en una sola fila
    out = []
    for name, items in sections:
        if not items:
            continue
        merged, nums = [], {}
        for keys, desc in items:
            m = _re.match(r"(Ir al escritorio|Llevar ventana al escritorio) (\d+)$", desc)
            if m and keys[-1].isdigit():
                key = (tuple(keys[:-1]), m.group(1))
                if key not in nums:
                    nums[key] = len(merged)
                    merged.append((keys[:-1] + ["1…0"], m.group(1) + " 1–10"))
                continue
            merged.append((keys, desc))
        out.append((name, merged))
    return out + EXTRA_KEYS


class Keys(Panel):
    """pantalla de atajos (Super+H): se lee de la config de i3 al abrir; escribir filtra"""
    name = "keys"

    def __init__(self, app, data):
        super().__init__(app, data)
        self.query = ""
        self.sections = []
        self.scroll_px = 0

    def resize_for_content(self):
        g = self.monitor()
        if (self.W, self.H) != (g.width, g.height):
            self.W, self.H = g.width, g.height
            self.set_size_request(self.W, self.H)
            self.resize(self.W, self.H)

    def place(self, g):
        return g.x, g.y

    def open_panel(self):
        self.query = ""
        self.scroll_px = 0
        self.sections = read_i3_bindings()
        super().open_panel()

    def on_key(self, w, e):
        k = e.keyval
        if k == Gdk.KEY_Escape:
            if self.query:
                self.query = ""
                self.scroll_px = 0
            else:
                self.close_panel()
        elif k == Gdk.KEY_BackSpace:
            self.query = self.query[:-1]
            self.scroll_px = 0
        elif k in (Gdk.KEY_Down, Gdk.KEY_Page_Down):
            self.scroll_px += 120
        elif k in (Gdk.KEY_Up, Gdk.KEY_Page_Up):
            self.scroll_px = max(0, self.scroll_px - 120)
        else:
            ch = Gdk.keyval_to_unicode(k)
            if ch and chr(ch).isprintable():
                self.query += chr(ch)
                self.scroll_px = 0
        self.area.queue_draw()
        return True

    def on_scroll(self, w, e):
        if e.direction == Gdk.ScrollDirection.DOWN:
            self.scroll_px += 80
        elif e.direction == Gdk.ScrollDirection.UP:
            self.scroll_px = max(0, self.scroll_px - 80)
        self.area.queue_draw()
        return True

    def on_draw(self, w, cr):
        cr.set_operator(cairo.OPERATOR_SOURCE)
        cr.set_source_rgba(0, 0, 0, 0.965)
        cr.paint()
        cr.set_operator(cairo.OPERATOR_OVER)
        self.zones = []
        a = self.get_allocation()
        self.paint(cr, a.width, a.height)
        return True

    def filtered(self):
        q = _plain(self.query.strip())
        if not q:
            return self.sections
        out = []
        for name, items in self.sections:
            hit = [(k, d) for k, d in items if q in _plain(d) or q in _plain(" ".join(k)) or q in _plain(name)]
            if hit:
                out.append((name, hit))
        return out

    def chip(self, cr, x, y, label):
        font(cr, MONO, 11)
        w = width(cr, label, 1) + 22
        fill_rrect(cr, x, y - 17, w, 26, 13, C["s2"])
        text(cr, label, x + 11, y + 1, MONO, 11, C["fg"], 1, 1)
        return w

    def paint(self, cr, W, H):
        X = int(W * 0.06)
        text(cr, "ATAJOS", X - 4, 120, DOTS, 72, C["fg"], 1, 4)
        # buscador
        qy = 112
        qx = X + 330
        fill_rrect(cr, qx, qy - 34, min(560, W - qx - X), 50, 25, C["s1"])
        q = self.query
        icon(cr, 0xF0349, qx + 26, qy - 1, 16, C["grey"])
        if q:
            tw = text(cr, q, qx + 48, qy, SANS, 16, C["fg"])
            col(cr, C["red"])
            cr.rectangle(qx + 50 + tw, qy - 18, 2, 22)
            cr.fill()
        else:
            col(cr, C["red"])
            cr.rectangle(qx + 48, qy - 18, 2, 22)
            cr.fill()
            text(cr, "escribe para buscar…", qx + 56, qy, SANS, 16, C["mute"])
        secs = self.filtered()
        n = sum(len(i) for _, i in secs)
        text(cr, f"{n} ATAJOS  ·  LEÍDOS DE ~/.CONFIG/I3/CONFIG", qx + min(560, W - qx - X) + 24, qy - 4, MONO, 10, C["grey"], 1, 2)
        # columnas que fluyen: cada sección completa en una columna; si no cabe, a la siguiente
        cols = 3
        cw = (W - 2 * X) / cols
        top = 190
        cr.save()
        cr.rectangle(0, top - 10, W, H - top - 60)
        cr.clip()
        ci, y = 0, top - self.scroll_px
        rows_y = [top - self.scroll_px] * cols
        for name, items in secs:
            need = 44 + len(items) * 36
            # columna con menos altura usada
            ci = min(range(cols), key=lambda i: rows_y[i])
            x, y = X + ci * cw, rows_y[ci]
            text(cr, up(name), x, y + 16, MONO, 10, C["red"] if self.query else C["grey"], 1, 2.5)
            y += 44
            for keys, desc in items:
                kx = x
                for i, k in enumerate(keys):
                    kx += self.chip(cr, kx, y, k) + 6
                text(cr, desc, max(kx + 10, x + 230), y, SANS, 14, C["fg"], 1, 0, "l", cw - max(kx - x + 10, 230) - 24)
                y += 36
            rows_y[ci] = y + 26
        cr.restore()
        self.max_scroll = max(0, max(rows_y) + self.scroll_px - H + 80)
        self.scroll_px = min(self.scroll_px, self.max_scroll)
        if not secs:
            text(cr, f"Nada coincide con «{self.query}».", X, top + 40, SANS_L, 28, C["grey"])
        text(cr, "ESCRIBE  BUSCAR        RUEDA / ↑↓  DESPLAZAR        ESC  BORRAR BÚSQUEDA · CERRAR",
             X, H - 34, MONO, 10, C["grey"], 1, 2.5)


# ── Escritorios (Super+Tab) ──────────────────────────────────────────────────
SKIP_CLASSES = {"stalonetray", "glyph-panel"}


def i3json(kind):
    try:
        return json.loads(sh(f"i3-msg -t {kind}", 3) or "null")
    except ValueError:
        return None


def ws_assignments():
    """{escritorio: monitor} según las líneas «workspace X output Y» de la config de i3"""
    var, out = {}, {}
    try:
        lines = open(f"{HOME}/.config/i3/config").read().splitlines()
    except OSError:
        return out
    for l in lines:
        m = _re.match(r"\s*set\s+(\$\w+)\s+(.+)", l)
        if m:
            var[m.group(1)] = m.group(2).strip().strip('"')
    for l in lines:
        m = _re.match(r"\s*workspace\s+(\S+)\s+output\s+(\S+)", l)
        if m:
            out[var.get(m.group(1), m.group(1)).strip('"')] = m.group(2)
    return out


class AppIcons:
    """icono y nombre de una app a partir de la clase de su ventana (archivos .desktop + tema de iconos)"""

    def __init__(self):
        self.map, self.cache = None, {}

    def build(self):
        self.map = {}
        for ai in Gio.AppInfo.get_all():
            if not isinstance(ai, Gio.DesktopAppInfo) or not ai.get_icon():
                continue
            did = (ai.get_id() or "").removesuffix(".desktop").lower()
            wm = (ai.get_startup_wm_class() or "").lower()
            for k in (wm, did, did.split(".")[-1]):
                if k:
                    self.map.setdefault(k, (ai.get_icon(), ai.get_name()))

    def get(self, cls, inst, size):
        key = (cls, inst, size)
        if key in self.cache:
            return self.cache[key]
        if self.map is None:
            self.build()
        theme = Gtk.IconTheme.get_default()
        cands = [c for c in (cls.lower(), inst.lower(), cls.lower().replace(" ", "-")) if c]
        pix, name = None, None
        found = next((self.map[c] for c in cands if c in self.map), None)
        if found:
            gic, name = found
            info = theme.lookup_by_gicon(gic, size, Gtk.IconLookupFlags.FORCE_SIZE)
            if info:
                try:
                    pix = info.load_icon()
                except GLib.Error:
                    pix = None
        if pix is None:
            for c in cands:
                if theme.has_icon(c):
                    try:
                        pix = theme.load_icon(c, size, Gtk.IconLookupFlags.FORCE_SIZE)
                        break
                    except GLib.Error:
                        pass
        self.cache[key] = (pix, name)
        return pix, name


class Spaces(Panel):
    """escritorios de cada monitor con los iconos de sus apps; arrastrar un icono a otro escritorio
    mueve la ventana · clic en un icono = ir a esa ventana · clic en un escritorio = ir a él"""
    name = "spaces"
    CARD_H = 250
    CELL_W, CELL_H = 78, 86

    def __init__(self, app, data):
        super().__init__(app, data)
        self.icons = AppIcons()
        self.sections = []
        self.press = None
        self.dragging = False
        self.cards, self.items = [], []

    # datos de i3
    def load(self):
        outs = sorted((o for o in (i3json("get_outputs") or []) if o.get("active")),
                      key=lambda o: (o["rect"]["x"], o["rect"]["y"]))
        wss = i3json("get_workspaces") or []
        tree = i3json("get_tree") or {}
        assign = ws_assignments()
        wins = {}

        def walk(n, ws):
            if n.get("type") == "workspace":
                ws = n.get("name")
            if n.get("window") and ws and not ws.startswith("__"):
                p = n.get("window_properties") or {}
                cls = p.get("class") or ""
                if cls not in SKIP_CLASSES and n.get("window_type") != "dock":
                    _, label = self.icons.get(cls, p.get("instance") or "", 44)
                    wins.setdefault(ws, []).append({
                        "id": n["id"], "ws": ws, "cls": cls, "inst": p.get("instance") or "",
                        "label": label or cls or (n.get("name") or "?"), "focused": n.get("focused")})
            for c in n.get("nodes", []) + n.get("floating_nodes", []):
                walk(c, ws)
        walk(tree, None)

        def numkey(n):
            try:
                return (0, int(n.split(":")[0]), n)
            except ValueError:
                return (1, 0, n)
        live = {w["name"]: w for w in wss}
        self.sections = []
        for i, o in enumerate(outs):
            names = [n for n, out in assign.items() if out == o["name"]]
            names += [w["name"] for w in wss if w["output"] == o["name"] and w["name"] not in names]
            names.sort(key=numkey)
            lst = [{"name": n, "focused": live.get(n, {}).get("focused", False),
                    "visible": live.get(n, {}).get("visible", False), "wins": wins.get(n, [])} for n in names]
            label = f"MONITOR {i + 1}  ·  {o['name']}" + ("  ·  PRINCIPAL" if o.get("primary") else "")
            self.sections.append((label, lst))

    # ventana
    def resize_for_content(self):
        g = self.monitor()
        W = min(g.width - 160, 1500)
        H = min(130 + len(self.sections) * (self.CARD_H + 64) + 40, g.height - 80)
        if (self.W, self.H) != (W, H):
            self.W, self.H = W, H
            self.set_size_request(W, H)
            self.resize(W, H)

    def place(self, g):
        return g.x + (g.width - self.W) // 2, g.y + (g.height - self.H) // 2

    def open_panel(self):
        self.press, self.dragging = None, False
        self.load()
        super().open_panel()

    def tick(self):                  # sin relecturas periódicas: solo al abrir y tras mover
        return True

    # acciones
    def i3(self, cmd):
        sh("i3-msg -q " + _shq(cmd), 3)

    def move_to(self, win, ws):
        self.i3(f'[con_id={win["id"]}] move container to workspace "{ws}"')
        self.load()
        self.area.queue_draw()

    def go_window(self, win):
        self.close_panel()
        self.i3(f'[con_id={win["id"]}] focus')

    def go_ws(self, ws):
        self.close_panel()
        self.i3(f'workspace "{ws}"')

    def at(self, lst, x, y):
        return next((z[4] for z in lst if z[0] <= x <= z[2] and z[1] <= y <= z[3]), None)

    # eventos
    def on_press(self, w, e):
        a = self.get_allocation()
        x, y = self.pos(e)
        if not (0 <= x <= a.width and 0 <= y <= a.height):
            self.close_panel()
            return True
        if e.button != 1:
            return True
        win = self.at(self.items, x, y)
        ws = self.at(self.cards, x, y)
        self.press = {"win": win, "ws": ws, "x": x, "y": y}
        self.dragging = False
        return True

    def on_motion(self, w, e):
        self.mouse = self.pos(e)
        p = self.press
        if p and p["win"] and not self.dragging and math.hypot(self.mouse[0] - p["x"], self.mouse[1] - p["y"]) > 6:
            self.dragging = True
        self.area.queue_draw()
        return True

    def on_release(self, w, e):
        p, dragging = self.press, self.dragging
        self.press, self.dragging = None, False
        if not p or e.button != 1:
            return True
        x, y = self.pos(e)
        target = self.at(self.cards, x, y)
        if dragging:
            if target and target != p["win"]["ws"]:
                self.move_to(p["win"], target)
            self.area.queue_draw()
        elif p["win"]:
            self.go_window(p["win"])
        elif p["ws"] and target == p["ws"]:
            self.go_ws(p["ws"])
        return True

    def on_scroll(self, w, e):
        return True

    def on_key(self, w, e):
        if e.keyval == Gdk.KEY_Escape or (e.keyval in (Gdk.KEY_Tab, Gdk.KEY_ISO_Left_Tab)
                                          and e.state & Gdk.ModifierType.MOD4_MASK):
            self.close_panel()
        return True

    # dibujo
    def draw_app(self, cr, win, cx, cy, size, a=1.0):
        pix, _ = self.icons.get(win["cls"], win["inst"], size)
        if pix:
            Gdk.cairo_set_source_pixbuf(cr, pix, cx - pix.get_width() / 2, cy - pix.get_height() / 2)
            cr.paint_with_alpha(a)
        else:
            fill_rrect(cr, cx - size / 2, cy - size / 2, size, size, size * 0.3, C["s3"], a)
            text(cr, up((win["label"] or "?")[:1]), cx, cy + size * 0.2, SANS_M, size * 0.5, C["fg"], a, 0, "c")

    def paint(self, cr, W, H):
        P, gap = 40, 14
        self.cards, self.items = [], []
        mx, my = self.mouse
        drag = self.press["win"] if (self.dragging and self.press) else None
        text(cr, "ESCRITORIOS", P, 80, DOTS, 44, C["fg"], 1, 3)
        text(cr, "ARRASTRA UNA APP A OTRO ESCRITORIO PARA MOVERLA", W - P, 72, MONO, 10, C["grey"], 1, 2, "r")
        y = 128
        for label, wss in self.sections:
            text(cr, label, P + 4, y, MONO, 10, C["grey"], 1, 2.5)
            y += 16
            n = max(len(wss), 1)
            cw = (W - 2 * P - gap * (n - 1)) / n
            for i, ws in enumerate(wss):
                x = P + i * (cw + gap)
                ch = self.CARD_H
                hot = drag is not None and x <= mx <= x + cw and y <= my <= y + ch and ws["name"] != drag["ws"]
                fill_rrect(cr, x, y, cw, ch, 24, C["s2"] if hot else C["bg"])
                if hot or ws["visible"]:
                    rrect(cr, x + 0.5, y + 0.5, cw - 1, ch - 1, 24)
                    col(cr, C["red"] if hot else C["s3"])
                    cr.set_line_width(1.5 if hot else 1)
                    cr.stroke()
                wins = ws["wins"]
                text(cr, ws["name"], x + 20, y + 46, DOTS, 30, C["fg"] if (wins or ws["visible"]) else C["mute"])
                if ws["focused"]:
                    dot(cr, x + cw - 24, y + 30, 4, C["red"])
                elif ws["visible"]:
                    dot(cr, x + cw - 24, y + 30, 3.5, C["grey"])
                text(cr, f"{len(wins)} APP" + ("S" if len(wins) != 1 else "") if wins else "VACÍO",
                     x + cw - (40 if (ws["focused"] or ws["visible"]) else 20), y + 34, MONO, 9,
                     C["grey"] if wins else C["mute"], 1, 2, "r")
                self.cards.append((x, y, x + cw, y + ch, ws["name"]))
                cols = max(1, int((cw - 16) // self.CELL_W))
                rows = max(1, int((ch - 66) // self.CELL_H))
                cap = cols * rows
                show = wins if len(wins) <= cap else wins[:cap - 1]
                ox = x + (cw - cols * self.CELL_W) / 2
                for j, wi in enumerate(show):
                    cx = ox + (j % cols) * self.CELL_W
                    cy = y + 62 + (j // cols) * self.CELL_H
                    box = (cx + 3, cy, cx + self.CELL_W - 3, cy + self.CELL_H - 6)
                    if not drag and box[0] <= mx <= box[2] and box[1] <= my <= box[3]:
                        fill_rrect(cr, box[0], box[1], box[2] - box[0], box[3] - box[1], 16, C["s2"])
                    elif wi["focused"]:
                        fill_rrect(cr, box[0], box[1], box[2] - box[0], box[3] - box[1], 16, C["s1"])
                    self.draw_app(cr, wi, cx + self.CELL_W / 2, cy + 30, 44, 0.25 if wi is drag else 1)
                    text(cr, wi["label"], cx + self.CELL_W / 2, cy + 70, SANS, 10,
                         C["fg"] if wi["focused"] else C["grey"], 1, 0, "c", self.CELL_W - 10)
                    self.items.append((*box, wi))
                if len(wins) > cap:
                    cx = ox + ((cap - 1) % cols) * self.CELL_W
                    cy = y + 62 + ((cap - 1) // cols) * self.CELL_H
                    text(cr, f"+{len(wins) - cap + 1}", cx + self.CELL_W / 2, cy + 38, SANS_M, 18, C["grey"], 1, 0, "c")
            y += self.CARD_H + 48
        text(cr, "ARRASTRAR  MOVER        CLIC EN APP  IR A ELLA        CLIC EN ESCRITORIO  IR A ÉL        ESC  CERRAR",
             P, H - 26, MONO, 9, C["grey"], 1, 2.5)
        if drag:                     # el icono sigue al ratón
            self.draw_app(cr, drag, mx, my, 52, 0.95)


def _shq(s):
    return "'" + s.replace("'", "'\\''") + "'"


# ── Dock (abajo al centro del monitor de la barra, siempre visible) ─────────
DOCK_FILE = f"{HOME}/.config/glyph/dock.json"
DOCK_DEFAULT = ["firefox.desktop", "kitty.desktop", "thunar.desktop", "steam.desktop"]
DOCK_H, DOCK_BOTTOM = 56, 6            # bar-gaps.py deja hueco abajo para esto (DOCK_SPACE allí)


def app_keys(ai):
    """nombres con los que una app puede aparecer como clase de ventana"""
    did = (ai.get_id() or "").removesuffix(".desktop").lower()
    keys = {did, did.split(".")[-1], did.split("-")[0]}
    wm = ai.get_startup_wm_class()
    if wm:
        keys.add(wm.lower())
    exe = (ai.get_executable() or "").split("/")[-1].lower()
    if exe and exe not in ("env", "flatpak", "sh", "bash"):
        keys.add(exe)
    return {k for k in keys if k}


class Dock(Gtk.Window):
    """apps fijadas + apps abiertas. Clic: abrir / ir a la ventana (otra vez = la siguiente de esa app).
    Clic derecho: fijar / quitar, nueva ventana, cerrar. Se redibuja solo con cambios de ventanas o el ratón."""
    CELL, ICON, PAD = 50, 36, 10

    def __init__(self, app):
        super().__init__(type=Gtk.WindowType.POPUP)
        self.app = app
        with __import__("warnings").catch_warnings():
            __import__("warnings").simplefilter("ignore")
            self.set_wmclass("glyph-panel", "glyph-panel")
        self.set_title("glyph-dock")
        self.set_app_paintable(True)
        vis = self.get_screen().get_rgba_visual()
        if vis:
            self.set_visual(vis)
        self.area = Gtk.DrawingArea()
        self.area.connect("draw", self.on_draw)
        self.add(self.area)
        self.area.add_events(Gdk.EventMask.BUTTON_PRESS_MASK | Gdk.EventMask.POINTER_MOTION_MASK
                             | Gdk.EventMask.LEAVE_NOTIFY_MASK)
        self.area.connect("button-press-event", self.on_press)
        self.area.connect("motion-notify-event", self.on_motion)
        self.area.connect("leave-notify-event", lambda *a: self.set_hover(None))
        self.theme = Gtk.IconTheme.get_default()
        self.icon_cache = {}
        self.wicons = AppIcons()
        self.pins = self.load_pins()
        self.wins = []                 # [{id, cls, inst, focused, scratch}]
        self.items = []                # [{"ai": DesktopAppInfo|None, "wins": [...], "pinned": bool, "label"}]
        self.cells = []
        self.hover = None
        self.cycle = {}
        self.fullscreen = self.game = False
        self.W, self.H = 200, DOCK_H + 34          # 34 px encima para la etiqueta del icono bajo el ratón
        self.rebuild()
        self.show_all()
        self.update_shape()
        self.place_weather()
        GLib.timeout_add_seconds(3, self.poll)
        threading.Thread(target=self.watch_i3, daemon=True).start()

    # ── apps fijadas ──
    def load_pins(self):
        try:
            with open(DOCK_FILE) as f:
                p = json.load(f)
                if isinstance(p, list):
                    return p
        except (OSError, ValueError):
            pass
        return list(DOCK_DEFAULT)

    def save_pins(self):
        tmp = DOCK_FILE + ".tmp"
        with open(tmp, "w") as f:
            json.dump(self.pins, f, indent=1)
        os.replace(tmp, DOCK_FILE)

    def appinfo(self, did):
        try:
            return Gio.DesktopAppInfo.new(did)
        except TypeError:
            return None

    def find_app(self, cls, inst):
        c, i = cls.lower(), inst.lower()
        if not hasattr(self, "_all"):
            self._all = [(ai, app_keys(ai)) for ai in Gio.AppInfo.get_all() if isinstance(ai, Gio.DesktopAppInfo)]
        return next((ai for ai, k in self._all if c in k or i in k), None)

    # ── modelo ──
    def rebuild(self):
        items, used = [], set()
        for did in self.pins:
            ai = self.appinfo(did)
            if not ai:
                continue
            keys = app_keys(ai)
            ws = [w for w in self.wins if w["cls"].lower() in keys or w["inst"].lower() in keys]
            used.update(w["id"] for w in ws)
            items.append({"ai": ai, "id": did, "wins": ws, "pinned": True, "label": ai.get_name()})
        extra = {}
        for w in self.wins:
            if w["id"] in used:
                continue
            ai = self.find_app(w["cls"], w["inst"])
            key = ai.get_id() if ai else "cls:" + w["cls"]
            if key not in extra:
                extra[key] = {"ai": ai, "id": ai.get_id() if ai else None, "wins": [], "pinned": False,
                              "label": ai.get_name() if ai else w["cls"], "cls": w["cls"], "inst": w["inst"]}
            extra[key]["wins"].append(w)
        self.items = items + list(extra.values())
        self.n_pinned = len(items)
        sep = 12 if extra and items else 0
        W = 2 * self.PAD + len(self.items) * self.CELL + sep
        g = Gdk.Display.get_default().get_monitor_at_point(BAR_OUTPUT_X + 1, 1).get_geometry()
        if W != self.W:
            self.W = W
            self.set_size_request(W, self.H)
            self.resize(W, self.H)
        self.move(self.dock_x(g, W), g.y + g.height - DOCK_BOTTOM - self.H)
        self.update_shape()
        self.place_weather(g)
        self.area.queue_draw()

    def side_pills(self):
        """islas a cada lado del dock, de dentro hacia fuera"""
        a = self.app
        left = [p for p in (getattr(a, "sysinfo", None), getattr(a, "wspill", None)) if p is not None]
        right = [p for p in (getattr(a, "weather", None), getattr(a, "status", None)) if p is not None]
        return left, right

    def dock_x(self, g, W):
        """dock + islas laterales van centrados juntos, como un solo grupo"""
        left, right = self.side_pills()
        lw = sum(p.W + 10 for p in left)
        rw = sum(10 + p.W for p in right)
        return g.x + (g.width - W - lw - rw) // 2 + lw

    def relayout(self):
        g = Gdk.Display.get_default().get_monitor_at_point(BAR_OUTPUT_X + 1, 1).get_geometry()
        self.move(self.dock_x(g, self.W), g.y + g.height - DOCK_BOTTOM - self.H)
        self.place_weather(g)
        return False

    def place_weather(self, g=None):
        """coloca las islas laterales (sistema y escritorios a la izquierda, clima y estado a la derecha)"""
        g = g or Gdk.Display.get_default().get_monitor_at_point(BAR_OUTPUT_X + 1, 1).get_geometry()
        y = g.y + g.height - DOCK_BOTTOM - DOCK_H
        x0 = self.dock_x(g, self.W)
        left, right = self.side_pills()
        x = x0
        for p in left:
            x -= 10 + p.W
            p.follow(x, y, self.get_visible())
        x = x0 + self.W
        for p in right:
            x += 10
            p.follow(x, y, self.get_visible())
            x += p.W

    def update_shape(self):
        try:
            self.input_shape_combine_region(cairo.Region(cairo.RectangleInt(0, self.H - DOCK_H, self.W, DOCK_H)))
        except Exception:
            pass

    # símbolos monocromos (JetBrainsMono Nerd Font) por palabra clave del id de la app o la clase de la ventana
    GLYPHS = [("wordcraft", 0xF0219), ("gridcraft", 0xF021B), ("deckcraft", 0xF0227), ("pdfcraft", 0xF0226),
              ("firefox", 0xF0239), ("brave", 0xF0498), ("helium", 0xF059F), ("chrom", 0xF02AF),
              ("kitty", 0xF018D), ("terminal", 0xF018D), ("alacritty", 0xF018D), ("konsole", 0xF018D),
              ("thunar", 0xF024B), ("nautilus", 0xF024B), ("nemo", 0xF024B), ("dolphin", 0xF024B),
              ("vscode", 0xF0A1E), ("visual studio code", 0xF0A1E), ("slack", 0xF04B1),
              ("zapzap", 0xF05A3), ("whatsapp", 0xF05A3), ("spotify", 0xF04C7),
              ("youtube-music", 0xF05C3), ("youtube", 0xF05C3),
              ("audiorelay", 0xF011C), ("audioconnect", 0xF011C), ("qbittorrent", 0xF01DA)]

    def glyph(self, it):
        key = "glyph:" + (it["id"] or it.get("cls") or "")
        if key in self.icon_cache:
            return self.icon_cache[key]
        hay = " ".join(filter(None, [(it["id"] or "").lower(), (it.get("cls") or "").lower(),
                                     (it.get("inst") or "").lower(), (it["label"] or "").lower()]))
        if it["ai"]:
            hay += " " + " ".join(app_keys(it["ai"]))
        cp = next((c for k, c in self.GLYPHS if k in hay), None)
        self.icon_cache[key] = cp
        return cp

    def glyph_centered(self, cr, cp, cx, cy, size):
        """centra el dibujo real del símbolo (su caja de tinta), no su avance de texto"""
        font(cr, ICON, size)
        ch = chr(cp)
        e = cr.text_extents(ch)
        cr.move_to(cx - (e.x_bearing + e.width / 2), cy - (e.y_bearing + e.height / 2))
        col(cr, C["fg"])
        cr.show_text(ch)

    def mono_icon(self, it):
        """apps sin símbolo propio: icono -symbolic del tema en blanco; si no hay, el icono en gris"""
        key = "mono:" + (it["id"] or it.get("cls") or "")
        if key in self.icon_cache:
            return self.icon_cache[key]
        pix = None
        gic = it["ai"].get_icon() if it["ai"] else None
        names = gic.get_names() if isinstance(gic, Gio.ThemedIcon) else []
        names = [n + "-symbolic" for n in names] + ([(it.get("cls") or "").lower() + "-symbolic"] if it.get("cls") else [])
        for n in names:
            info = self.theme.lookup_icon(n, 20, Gtk.IconLookupFlags.FORCE_SIZE)
            if info:
                try:
                    white = Gdk.RGBA()
                    white.parse("#F2F2F2")
                    pix = info.load_symbolic(white, None, None, None)[0]
                    break
                except GLib.Error:
                    pix = None
        if pix is None:
            base = self.icon(it)
            if base:
                small = base.scale_simple(24, 24, GdkPixbuf.InterpType.BILINEAR)
                small.saturate_and_pixelate(small, 0.0, False)        # escala de grises
                pix = small
        self.icon_cache[key] = pix
        return pix

    def icon(self, it):
        key = it["id"] or it.get("cls")
        if key in self.icon_cache:
            return self.icon_cache[key]
        pix = None
        if it["ai"] and it["ai"].get_icon():
            info = self.theme.lookup_by_gicon(it["ai"].get_icon(), self.ICON, Gtk.IconLookupFlags.FORCE_SIZE)
            if info:
                try:
                    pix = info.load_icon()
                except GLib.Error:
                    pix = None
        if pix is None and it.get("cls"):
            pix, _ = self.wicons.get(it["cls"], it.get("inst", ""), self.ICON)
        self.icon_cache[key] = pix
        return pix

    # ── i3 ──
    def watch_i3(self):
        try:
            import i3ipc
        except ImportError:
            return

        def refresh(c, e=None):
            if e is not None and getattr(e, "change", "") in ("title", "mark"):
                return                       # los títulos cambian a cada rato (p. ej. YouTube): no afectan al dock
            try:
                tree = c.get_tree()
                wins = []
                for n in tree.leaves() + [l for s in tree.scratchpad().floating_nodes for l in s.leaves()]:
                    if not n.window:
                        continue
                    cls = n.window_class or ""
                    if cls in SKIP_CLASSES or cls == "stalonetray":
                        continue
                    ws = n.workspace()
                    wins.append({"id": n.id, "cls": cls, "inst": n.window_instance or "", "focused": n.focused,
                                 "scratch": bool(ws and ws.name == "__i3_scratch")})
                out = next((o.name for o in c.get_outputs() if o.active and o.rect.x == BAR_OUTPUT_X), None)
                ws_name = next((w.name for w in c.get_workspaces() if w.visible and w.output == out), None)
                wsn = next((w for w in tree.workspaces() if w.name == ws_name), None)
                fs = bool(wsn and any(d.fullscreen_mode == 1 for d in wsn.descendants()))
            except Exception:
                return
            GLib.idle_add(self.set_state, wins, fs)
        while True:
            try:
                c = i3ipc.Connection()
                refresh(c)
                for ev in (i3ipc.Event.WINDOW, i3ipc.Event.WORKSPACE_FOCUS):
                    c.on(ev, refresh)
                c.main()
            except Exception:
                pass
            time.sleep(3)

    def set_state(self, wins, fs):
        simple = lambda ws: [(w["id"], w["cls"], w["focused"], w["scratch"]) for w in ws]
        if simple(wins) != simple(self.wins):
            self.wins = wins
            self.rebuild()
        if fs != self.fullscreen:
            self.fullscreen = fs
            self.update_visibility()
        return False

    def poll(self):
        g = os.path.exists(f"/tmp/glyph-game-{USER}")
        if g != self.game:
            self.game = g
            self.update_visibility()
        return True

    def update_visibility(self):
        hide = self.fullscreen or self.game or getattr(self.app, "locked", False)
        if hide and self.get_visible():
            self.hide()
        elif not hide and not self.get_visible():
            self.show_all()
            self.rebuild()
        self.place_weather()

    # ── ratón ──
    def cell_at(self, x, y):
        if y < self.H - DOCK_H:
            return None
        return next((i for i, (x1, x2) in enumerate(self.cells) if x1 <= x <= x2), None)

    def set_hover(self, i):
        if i != self.hover:
            self.hover = i
            if not getattr(self, "zoom_tick", None):          # animación sincronizada con el refresco
                self.zoom_tick = self.area.add_tick_callback(self.zoom_step)
            self.area.queue_draw()
        return False

    # aumento al pasar el ratón (como el dock de macOS): el icono crece y sus vecinos un poco
    def zoom_target(self, i):
        if self.hover is None:
            return 1.0
        d = abs(i - self.hover)
        return 1.24 if d == 0 else 1.08 if d == 1 else 1.0

    def zoom_step(self, widget, clock):
        if not hasattr(self, "zoom"):
            self.zoom = {}
        moving = False
        for i in range(len(self.items)):
            cur = self.zoom.get(i, 1.0)
            t = self.zoom_target(i)
            nxt = cur + (t - cur) * 0.28
            if abs(t - nxt) < 0.004:
                nxt = t
            else:
                moving = True
            self.zoom[i] = nxt
        self.area.queue_draw()
        if not moving:
            self.zoom_tick = None
            return False
        return True

    def on_motion(self, w, e):
        self.set_hover(self.cell_at(e.x, e.y))
        return True

    def i3(self, cmd):
        run("i3-msg -q " + _shq(cmd))

    def launch(self, it):
        if it["ai"]:
            try:
                it["ai"].launch([], None)
            except GLib.Error:
                pass

    def activate(self, it):
        ws = it["wins"]
        if not ws:
            self.launch(it)
            return
        key = it["id"] or it.get("cls")
        focused = next((k for k, w in enumerate(ws) if w["focused"]), None)
        k = 0 if focused is None else (focused + 1) % len(ws)      # ya enfocada → la siguiente de la app
        w = ws[k]
        if w["scratch"]:
            self.i3(f'[con_id={w["id"]}] scratchpad show')
        else:
            self.i3(f'[con_id={w["id"]}] focus')

    def on_press(self, w, e):
        i = self.cell_at(e.x, e.y)
        if i is None:
            return True
        it = self.items[i]
        if e.button == 1:
            self.activate(it)
        elif e.button == 2:
            self.launch(it)
        elif e.button == 3:
            self.menu(it, e)
        return True

    def menu(self, it, e):
        m = Gtk.Menu()

        def add(label, fn):
            mi = Gtk.MenuItem(label=label)
            mi.connect("activate", lambda *_: fn())
            m.append(mi)
        if it["ai"]:
            add("Nueva ventana", lambda: self.launch(it))
        if it["id"]:
            if it["pinned"]:
                add("Quitar del dock", lambda: self.unpin(it["id"]))
            else:
                add("Fijar en el dock", lambda: self.pin(it["id"]))
        if it["wins"]:
            n = len(it["wins"])
            add("Cerrar" if n == 1 else f"Cerrar las {n} ventanas",
                lambda: [self.i3(f'[con_id={w["id"]}] kill') for w in it["wins"]])
        m.show_all()
        m.attach_to_widget(self.area, None)
        m.popup_at_pointer(e)

    def pin(self, did):
        if did not in self.pins:
            self.pins.append(did)
            self.save_pins()
            self.rebuild()

    def unpin(self, did):
        if did in self.pins:
            self.pins.remove(did)
            self.save_pins()
            self.rebuild()

    # ── dibujo ──
    def on_draw(self, w, cr):
        cr.set_operator(cairo.OPERATOR_SOURCE)
        cr.set_source_rgba(0, 0, 0, 0)
        cr.paint()
        cr.set_operator(cairo.OPERATOR_OVER)
        top = self.H - DOCK_H
        rrect(cr, 0.5, top + 0.5, self.W - 1, DOCK_H - 1, 20)
        col(cr, C["s1"], 0.82)              # mismo fondo que la barra (conky: C.s1 al 82 %)
        cr.fill_preserve()
        col(cr, C["s2"])
        cr.set_line_width(1)
        cr.stroke()
        self.cells = []
        x = self.PAD
        for i, it in enumerate(self.items):
            if i == self.n_pinned and i > 0:
                col(cr, C["s3"])
                cr.rectangle(x + 5, top + 14, 1, DOCK_H - 28)
                cr.fill()
                x += 12
            cx, cy = x + self.CELL / 2, top + DOCK_H / 2 - 3
            # estilo Nothing: círculo oscuro con el símbolo de la app en blanco (monocromo); crece bajo el ratón
            z = getattr(self, "zoom", {}).get(i, 1.0)
            cy -= (z - 1) * 14                                   # al crecer, sube un poco
            dot(cr, cx, cy, 20 * z, C["s3"] if i == self.hover else C["s2"])
            cp = self.glyph(it)
            if cp:
                self.glyph_centered(cr, cp, cx, cy, 19 * z)
            else:
                pix = self.mono_icon(it)
                if pix:
                    cr.save()
                    cr.translate(cx, cy)
                    cr.scale(z, z)
                    Gdk.cairo_set_source_pixbuf(cr, pix, -pix.get_width() / 2, -pix.get_height() / 2)
                    cr.paint()
                    cr.restore()
                else:
                    text(cr, up((it["label"] or "?")[:1]), cx, cy + 6, SANS_M, 16, C["fg"], 1, 0, "c")
            n = len(it["wins"])
            if n:
                foc = any(w_["focused"] for w_ in it["wins"])
                for k in range(min(n, 3)):
                    off = (k - (min(n, 3) - 1) / 2) * 6
                    dot(cr, cx + off, top + DOCK_H - 6, 2, C["red"] if foc else C["grey"])
            self.cells.append((x, x + self.CELL))
            x += self.CELL
        # etiqueta del icono bajo el ratón
        if self.hover is not None and self.hover < len(self.items):
            x1, x2 = self.cells[self.hover]
            label = self.items[self.hover]["label"] or ""
            font(cr, SANS, 11)
            tw = width(cr, label) + 22
            lx = max(2, min((x1 + x2) / 2 - tw / 2, self.W - tw - 2))
            fill_rrect(cr, lx, 2, tw, 26, 13, C["bg"])
            text(cr, label, lx + 11, 19, SANS, 11, C["fg"])
        return True


# ── Pestañas propias (debajo de los grupos en pestañas de i3) ───────────────
TAB_H, TAB_GAP, TAB_MAXW = 32, 8, 240     # bar-gaps.py reserva TAB_GAP + TAB_H debajo del grupo


def _short_title(title, cls):
    """«archivo.py - proyecto - Visual Studio Code» → «archivo.py»"""
    t = (title or cls or "").strip()
    for sep in (" - ", " — ", " | "):
        if sep in t:
            first = t.split(sep)[0].strip()
            if first:
                return first
    return t


class TabBar(Gtk.Window):
    """una barra de pestañas (píldoras) para un grupo de i3; clic = ir · rueda = cambiar · clic central = cerrar"""

    def __init__(self, owner):
        super().__init__(type=Gtk.WindowType.POPUP)
        self.owner = owner
        with __import__("warnings").catch_warnings():
            __import__("warnings").simplefilter("ignore")
            self.set_wmclass("glyph-panel", "glyph-panel")
        self.set_title("glyph-tabs")
        self.set_app_paintable(True)
        vis = self.get_screen().get_rgba_visual()
        if vis:
            self.set_visual(vis)
        self.area = Gtk.DrawingArea()
        self.area.connect("draw", self.on_draw)
        self.add(self.area)
        self.area.add_events(Gdk.EventMask.BUTTON_PRESS_MASK | Gdk.EventMask.POINTER_MOTION_MASK
                             | Gdk.EventMask.LEAVE_NOTIFY_MASK | Gdk.EventMask.SCROLL_MASK)
        self.area.connect("button-press-event", self.on_press)
        self.area.connect("motion-notify-event", self.on_motion)
        self.area.connect("leave-notify-event", lambda *a: self.set_hover(None))
        self.area.connect("scroll-event", self.on_scroll)
        self.group = None
        self.cells = []
        self.hover = None
        self.geo = None

    def update(self, group):
        self.group = group
        n = max(1, len(group["tabs"]))
        tw = min(TAB_MAXW, (group["w"] - 16 - 6 * (n - 1)) / n)
        W = int(tw * n + 6 * (n - 1))
        x = group["x"] + (group["w"] - W) // 2
        y = group["y"] + group["h"] + TAB_GAP if group["below"] else group["y"] + group["h"] - TAB_H - 6
        geo = (x, y, W, TAB_H)
        if geo != self.geo:
            self.geo = geo
            self.set_size_request(W, TAB_H)
            self.resize(W, TAB_H)
            self.move(x, y)
        self.tw = tw
        if not self.get_visible():
            self.show_all()
        self.area.queue_draw()

    def set_hover(self, i):
        if i != self.hover:
            self.hover = i
            self.area.queue_draw()
        return False

    def cell_at(self, x):
        return next((i for i, (x1, x2) in enumerate(self.cells) if x1 <= x <= x2), None)

    def on_motion(self, w, e):
        self.set_hover(self.cell_at(e.x))
        return True

    def i3(self, cmd):
        run("i3-msg -q " + _shq(cmd))

    def on_press(self, w, e):
        i = self.cell_at(e.x)
        if i is None or not self.group:
            return True
        t = self.group["tabs"][i]
        if e.button == 1:
            self.i3(f'[con_id={t["id"]}] focus')
        elif e.button == 2:
            self.i3(f'[con_id={t["id"]}] kill')
        return True

    def on_scroll(self, w, e):
        if not self.group:
            return True
        tabs = self.group["tabs"]
        k = next((i for i, t in enumerate(tabs) if t["active"]), 0)
        d = 1 if e.direction == Gdk.ScrollDirection.DOWN else -1 if e.direction == Gdk.ScrollDirection.UP else 0
        if d:
            self.i3(f'[con_id={tabs[(k + d) % len(tabs)]["id"]}] focus')
        return True

    def on_draw(self, w, cr):
        cr.set_operator(cairo.OPERATOR_SOURCE)
        cr.set_source_rgba(0, 0, 0, 0)
        cr.paint()
        cr.set_operator(cairo.OPERATOR_OVER)
        self.cells = []
        if not self.group:
            return True
        x = 0
        for i, t in enumerate(self.group["tabs"]):
            tw = self.tw
            act = t["active"]
            hov = i == self.hover
            rrect(cr, x + 0.5, 0.5, tw - 1, TAB_H - 1, TAB_H / 2)
            col(cr, C["s2"] if act else (C["s2"] if hov else C["s1"]), 0.95 if act else 0.82)
            cr.fill_preserve()
            col(cr, C["s3"] if act else C["s2"], 0.9)
            cr.set_line_width(1)
            cr.stroke()
            cy = TAB_H / 2
            # símbolo de la app (monocromo, como el dock) o punto
            cp = t.get("glyph")
            if cp:
                font(cr, ICON, 13)
                ex = cr.text_extents(chr(cp))
                col(cr, C["fg"] if act else C["grey"])
                cr.move_to(x + 16 - (ex.x_bearing + ex.width / 2), cy - (ex.y_bearing + ex.height / 2))
                cr.show_text(chr(cp))
            else:
                dot(cr, x + 16, cy, 3, C["fg"] if act else C["grey"])
            if t["urgent"]:
                dot(cr, x + tw - 14, cy, 3.5, C["red"])
            text(cr, t["label"], x + 30, cy + 4, SANS_M if act else SANS, 11, C["fg"] if act else C["grey"],
                 1, 0, "l", tw - 30 - (24 if t["urgent"] else 14))
            if act:                                   # línea roja de la pestaña activa
                fill_rrect(cr, x + tw / 2 - 9, TAB_H - 4, 18, 2.5, 1.2, C["red"] if self.group["focused"] else C["grey"])
            self.cells.append((x, x + tw))
            x += tw + 6
        return True


class TabBars:
    """sigue a i3 y mantiene una barra de pestañas por cada grupo en pestañas/apilado visible"""

    def __init__(self, app):
        self.app = app
        self.bars = {}
        self.last = None
        threading.Thread(target=self.watch, daemon=True).start()

    def watch(self):
        try:
            import i3ipc
        except ImportError:
            return

        def scan(c, e=None):
            try:
                groups = self.collect(c)
            except Exception:
                return
            GLib.idle_add(self.apply, groups)
        while True:
            try:
                c = i3ipc.Connection()
                scan(c)
                for ev in (i3ipc.Event.WINDOW, i3ipc.Event.WORKSPACE, i3ipc.Event.BINDING, i3ipc.Event.OUTPUT,
                           i3ipc.Event.TICK):
                    c.on(ev, scan)
                c.main()
            except Exception:
                pass
            time.sleep(3)

    def collect(self, c):
        game = os.path.exists(f"/tmp/glyph-game-{USER}")
        visible = {w.name for w in c.get_workspaces() if w.visible}
        inner = int(gp.load()["windows"]["inner"])
        groups = []
        for ws in c.get_tree().workspaces():
            if ws.name not in visible or game:
                continue
            if any(d.fullscreen_mode == 1 for d in ws.descendants()):
                continue
            ws_bottom = ws.rect.y + ws.rect.height - inner
            for con in ws.descendants():
                if con.layout not in ("tabbed", "stacked") or not con.nodes or con.floating in ("auto_on", "user_on"):
                    continue
                active_id = con.focus[0] if con.focus else None
                tabs = []
                for ch in con.nodes:
                    leaf = ch if ch.window else next((l for l in ch.leaves() if l.window), None)
                    cls = (leaf.window_class or "") if leaf else ""
                    inst = (leaf.window_instance or "") if leaf else ""
                    hay = f"{cls} {inst}".lower()
                    tabs.append({"id": ch.id, "active": ch.id == active_id,
                                 "label": _short_title(leaf.name if leaf else ch.name, cls) or "…",
                                 "urgent": bool(ch.urgent or (leaf and leaf.urgent)),
                                 "glyph": next((g for k, g in Dock.GLYPHS if k in hay), None)})
                groups.append({"id": con.id, "x": con.rect.x, "y": con.rect.y, "w": con.rect.width,
                               "h": con.rect.height, "tabs": tabs,
                               "below": con.rect.y + con.rect.height >= ws_bottom - 2,
                               "focused": any(d.focused for d in con.descendants())})
        return groups

    def apply(self, groups):
        if getattr(self.app, "locked", False):
            groups = []
        key = json.dumps(groups, sort_keys=True)
        if key == self.last:
            return False
        self.last = key
        seen = set()
        for g in groups:
            seen.add(g["id"])
            bar = self.bars.get(g["id"])
            if bar is None:
                bar = self.bars[g["id"]] = TabBar(self)
            bar.update(g)
        for gid in list(self.bars):
            if gid not in seen:
                self.bars.pop(gid).destroy()
        return False


# ── Lanzador de apps (Super) ────────────────────────────────────────────────
LAUNCH_STATS = f"{CACHE}/launcher.json"


def _calc(q):
    """calculadora sencilla y segura (solo números y + - * / % ** paréntesis)"""
    import ast
    import operator as op
    ops = {ast.Add: op.add, ast.Sub: op.sub, ast.Mult: op.mul, ast.Div: op.truediv, ast.Mod: op.mod,
           ast.Pow: op.pow, ast.USub: op.neg, ast.UAdd: op.pos}

    def ev(n):
        if isinstance(n, ast.Constant) and isinstance(n.value, (int, float)):
            return n.value
        if isinstance(n, ast.BinOp) and type(n.op) in ops:
            if isinstance(n.op, ast.Pow) and abs(ev(n.right)) > 64:
                raise ValueError
            return ops[type(n.op)](ev(n.left), ev(n.right))
        if isinstance(n, ast.UnaryOp) and type(n.op) in ops:
            return ops[type(n.op)](ev(n.operand))
        raise ValueError
    q = q.replace("x", "*").replace(",", ".").replace("^", "**")
    if not _re.fullmatch(r"[\d\s.+\-*/%()]+", q) or not _re.search(r"\d\s*[+\-*/%]", q):
        return None
    try:
        r = ev(ast.parse(q, mode="eval").body)
    except Exception:
        return None
    return f"{r:,.6g}".replace(",", " ") if isinstance(r, float) else f"{r:,}".replace(",", " ")


class Launcher(Panel):
    """lanzador a pantalla completa (Super): reloj de puntos, buscador y cuadrícula de apps en círculos
    monocromos como el dock. Escribir filtra · flechas mueven · Enter abre · Esc borra/cierra · cuenta con
    lo que más usas para ponerlo primero. Si escribes una operación (12*8) muestra el resultado (Enter = copiar)."""
    name = "launcher"
    CELL_W, CELL_H, R = 116, 118, 32

    def __init__(self, app, data):
        super().__init__(app, data)
        self.query = ""
        self.apps = []
        self.sel = 0
        self.top = 0
        self.cells = []
        try:
            with open(LAUNCH_STATS) as f:
                self.stats = json.load(f)
        except (OSError, ValueError):
            self.stats = {}

    def resize_for_content(self):
        g = self.monitor()
        if (self.W, self.H) != (g.width, g.height):
            self.W, self.H = g.width, g.height
            self.set_size_request(self.W, self.H)
            self.resize(self.W, self.H)

    def place(self, g):
        return g.x, g.y

    def tick(self):                       # el reloj cambia cada minuto: basta con redibujar de vez en cuando
        self.area.queue_draw()
        return True

    def load_apps(self):
        seen, out = set(), []
        for ai in Gio.AppInfo.get_all():
            if not isinstance(ai, Gio.DesktopAppInfo) or not ai.should_show():
                continue
            did = ai.get_id() or ""
            if did in seen:
                continue
            seen.add(did)
            out.append({"ai": ai, "id": did, "label": ai.get_name() or did, "cls": "", "inst": "", "wins": [],
                        "hay": " ".join(filter(None, [ai.get_name(), ai.get_generic_name() or "",
                                                       " ".join(ai.get_keywords() or []),
                                                       (ai.get_executable() or "").split("/")[-1], did])).lower()})
        out.sort(key=lambda a: (-self.stats.get(a["id"], 0), a["label"].lower()))
        self.apps = out

    def open_panel(self):
        self.query, self.sel, self.top = "", 0, 0
        self.load_apps()
        super().open_panel()

    def filtered(self):
        q = _plain(self.query.strip())
        if not q:
            return self.apps
        starts = [a for a in self.apps if _plain(a["label"]).startswith(q)]
        rest = [a for a in self.apps if a not in starts and q in _plain(a["hay"])]
        return starts + rest

    def launch(self, a):
        self.close_panel()
        self.stats[a["id"]] = self.stats.get(a["id"], 0) + 1
        try:
            tmp = LAUNCH_STATS + ".tmp"
            with open(tmp, "w") as f:
                json.dump(self.stats, f)
            os.replace(tmp, LAUNCH_STATS)
        except OSError:
            pass
        try:
            a["ai"].launch([], None)
        except GLib.Error:
            pass

    def cols(self):
        return max(3, min(9, int(self.W * 0.66) // self.CELL_W))

    def on_key(self, w, e):
        k = e.keyval
        items = self.filtered()
        cols = self.cols()
        calc = _calc(self.query) if self.query else None
        if k in (Gdk.KEY_Escape, Gdk.KEY_F12, Gdk.KEY_Super_L, Gdk.KEY_Super_R):
            if k == Gdk.KEY_Escape and self.query:
                self.query, self.sel, self.top = "", 0, 0
            else:
                self.close_panel()
                return True
        elif k in (Gdk.KEY_Return, Gdk.KEY_KP_Enter):
            if calc:
                run(f"printf %s {_shq(calc.replace(' ', ''))} | xclip -selection clipboard")
                self.close_panel()
                return True
            if items:
                self.launch(items[min(self.sel, len(items) - 1)])
                return True
        elif k == Gdk.KEY_BackSpace:
            self.query = self.query[:-1]
            self.sel, self.top = 0, 0
        elif k == Gdk.KEY_Right:
            self.sel = min(len(items) - 1, self.sel + 1)
        elif k == Gdk.KEY_Left:
            self.sel = max(0, self.sel - 1)
        elif k == Gdk.KEY_Down:
            self.sel = min(len(items) - 1, self.sel + cols)
        elif k == Gdk.KEY_Up:
            self.sel = max(0, self.sel - cols)
        else:
            ch = Gdk.keyval_to_unicode(k)
            if ch and chr(ch).isprintable():
                self.query += chr(ch)
                self.sel, self.top = 0, 0
        self.area.queue_draw()
        return True

    def on_scroll(self, w, e):
        rows = (len(self.filtered()) + self.cols() - 1) // self.cols()
        if e.direction == Gdk.ScrollDirection.DOWN:
            self.top = min(max(0, rows - 1), self.top + 1)
        elif e.direction == Gdk.ScrollDirection.UP:
            self.top = max(0, self.top - 1)
        self.area.queue_draw()
        return True

    def on_motion(self, w, e):
        self.mouse = self.pos(e)
        i = self.cell_at(*self.mouse)
        if i is not None and i != self.sel:
            self.sel = i
            self.area.queue_draw()
        return True

    def cell_at(self, x, y):
        return next((i for (x1, y1, x2, y2, i) in self.cells if x1 <= x <= x2 and y1 <= y <= y2), None)

    def on_press(self, w, e):
        x, y = self.pos(e)
        i = self.cell_at(x, y)
        items = self.filtered()
        if i is not None and e.button == 1 and i < len(items):
            self.launch(items[i])
        elif i is None:
            self.close_panel()                 # clic en el vacío = cerrar
        return True

    def on_draw(self, w, cr):
        cr.set_operator(cairo.OPERATOR_SOURCE)
        cr.set_source_rgba(0, 0, 0, 0.88)
        cr.paint()
        cr.set_operator(cairo.OPERATOR_OVER)
        a = self.get_allocation()
        self.paint(cr, a.width, a.height)
        return True

    def paint(self, cr, W, H):
        # reloj y fecha
        t = clock_text() + ("" if not ampm() else "")
        text(cr, t, W / 2, H * 0.17, DOTS, 92, C["fg"], 1, 4, "c")
        text(cr, time.strftime("%A %d %B").lower(), W / 2, H * 0.17 + 44, SANS, 16, C["grey"], 1, 0, "c")
        # buscador (píldora)
        sw, sh_ = 560, 52
        sx, sy = (W - sw) / 2, H * 0.29
        rrect(cr, sx, sy, sw, sh_, sh_ / 2)
        col(cr, C["s1"], 0.95)
        cr.fill_preserve()
        col(cr, C["s3"])
        cr.set_line_width(1)
        cr.stroke()
        icon(cr, 0xF0349, sx + 30, sy + 33, 17, C["grey"])
        if self.query:
            tw = text(cr, self.query, sx + 54, sy + 33, SANS, 17, C["fg"], 1, 0, "l", sw - 90)
            fill_rrect(cr, sx + 57 + min(tw, sw - 90), sy + 15, 2, 22, 1, C["red"])
        else:
            fill_rrect(cr, sx + 54, sy + 15, 2, 22, 1, C["red"])
            text(cr, "buscar apps…", sx + 62, sy + 33, SANS, 17, C["mute"])
        items = self.filtered()
        calc = _calc(self.query) if self.query else None
        gy = sy + sh_ + 44
        if calc:                               # resultado de la calculadora
            text(cr, "= " + calc, W / 2, gy + 10, DOTS, 44, C["fg"], 1, 2, "c")
            text(cr, "ENTER  COPIAR RESULTADO", W / 2, gy + 44, MONO, 9, C["grey"], 1, 2.5, "c")
            gy += 90
        # cuadrícula
        cols = self.cols()
        gw = cols * self.CELL_W
        gx = (W - gw) / 2
        rows_fit = max(1, int((H - gy - 70) // self.CELL_H))
        srow = self.sel // cols                 # que la selección siempre se vea
        if srow < self.top:
            self.top = srow
        elif srow >= self.top + rows_fit:
            self.top = srow - rows_fit + 1
        self.cells = []
        dock = self.app.dock
        if not items:
            text(cr, f"Nada coincide con «{self.query}».", W / 2, gy + 40, SANS_L, 22, C["grey"], 1, 0, "c")
        for i in range(self.top * cols, min(len(items), (self.top + rows_fit) * cols)):
            it = items[i]
            r, c = divmod(i - self.top * cols, cols)
            cx = gx + c * self.CELL_W + self.CELL_W / 2
            cy = gy + r * self.CELL_H + self.R + 6
            sel = i == self.sel
            dot(cr, cx, cy, self.R + (3 if sel else 0), C["s3"] if sel else C["s2"])
            if sel:                                                # anillo rojo fino en la elegida
                cr.new_sub_path()
                cr.arc(cx, cy, self.R + 6, 0, 2 * math.pi)
                col(cr, C["red"], 0.8)
                cr.set_line_width(1.5)
                cr.stroke()
            cp = dock.glyph(it)
            if cp:
                dock.glyph_centered(cr, cp, cx, cy, 26)
            else:
                pix = dock.mono_icon(it)
                if pix:
                    cr.save()
                    cr.translate(cx, cy)
                    cr.scale(1.3, 1.3)
                    Gdk.cairo_set_source_pixbuf(cr, pix, -pix.get_width() / 2, -pix.get_height() / 2)
                    cr.paint()
                    cr.restore()
                else:
                    text(cr, up(it["label"][:1]), cx, cy + 8, SANS_M, 22, C["fg"], 1, 0, "c")
            text(cr, it["label"], cx, cy + self.R + 24, SANS_M if sel else SANS, 11.5,
                 C["fg"] if sel else C["grey"], 1, 0, "c", self.CELL_W - 12)
            self.cells.append((cx - self.CELL_W / 2, cy - self.R - 6, cx + self.CELL_W / 2, cy + self.R + 32, i))
        total_rows = (len(items) + cols - 1) // cols
        if total_rows > rows_fit:
            text(cr, f"{self.top + 1}–{min(total_rows, self.top + rows_fit)} / {total_rows}", W / 2, H - 52,
                 MONO, 9, C["mute"], 1, 2, "c")
        text(cr, "ESCRIBE  BUSCAR      ↑↓←→  MOVER      ENTER  ABRIR      ESC  CERRAR", W / 2, H - 28,
             MONO, 9, C["grey"], 1, 2.5, "c")


# ── Isla del sistema (a la izquierda del dock): CPU · RAM · GPU ─────────────
class NVGpu:
    """uso, temperatura y memoria de la GPU NVIDIA leídos por NV-CONTROL (libXNVCtrl) dentro del proceso:
    ~0,5 ms por lectura (nvidia-settings tarda medio segundo y gasta CPU en cada llamada)"""

    def __init__(self):
        import ctypes as ct
        self.ct = ct
        self.x11 = ct.CDLL("libX11.so.6")
        self.nv = ct.CDLL("libXNVCtrl.so.0")
        self.x11.XOpenDisplay.restype = ct.c_void_p
        self.x11.XOpenDisplay.argtypes = [ct.c_char_p]
        self._h = ct.CFUNCTYPE(ct.c_int, ct.c_void_p, ct.c_void_p)(lambda d, e: 0)   # sin cerrar por errores X
        self.x11.XSetErrorHandler(self._h)
        self.dpy = ct.c_void_p(self.x11.XOpenDisplay(None))

    def ival(self, attr):
        v = self.ct.c_int(-1)
        ok = self.nv.XNVCTRLQueryTargetAttribute(self.dpy, 1, 0, 0, attr, self.ct.byref(v))
        return v.value if ok else None

    def read(self):
        p = self.ct.c_char_p()
        util = None
        if self.nv.XNVCTRLQueryTargetStringAttribute(self.dpy, 1, 0, 0, 53, self.ct.byref(p)) and p.value:
            m = _re.search(rb"graphics=(\d+)", p.value)
            util = int(m.group(1)) if m else None
        return {"util": util, "temp": self.ival(60), "vram_total": self.ival(393), "vram_used": self.ival(394)}


class SysPill(Gtk.Window):
    """CPU, RAM y GPU en uso; al pasar el ratón, temperaturas y memoria. Clic = monitor del sistema (btop)."""
    W, H = 216, DOCK_H

    def __init__(self, app):
        super().__init__(type=Gtk.WindowType.POPUP)
        self.app = app
        with __import__("warnings").catch_warnings():
            __import__("warnings").simplefilter("ignore")
            self.set_wmclass("glyph-panel", "glyph-panel")
        self.set_title("glyph-system")
        self.set_app_paintable(True)
        vis = self.get_screen().get_rgba_visual()
        if vis:
            self.set_visual(vis)
        self.area = Gtk.DrawingArea()
        self.area.connect("draw", self.on_draw)
        self.add(self.area)
        self.area.add_events(Gdk.EventMask.BUTTON_PRESS_MASK | Gdk.EventMask.ENTER_NOTIFY_MASK
                             | Gdk.EventMask.LEAVE_NOTIFY_MASK)
        self.area.connect("button-press-event", lambda *a: (run(f'{SCRIPTS}/scratch.sh btop "kitty --class btop -e btop"'), True)[1])
        self.area.connect("enter-notify-event", lambda *a: self.set_hover(True))
        self.area.connect("leave-notify-event", lambda *a: self.set_hover(False))
        self.set_size_request(self.W, self.H)
        self.hover = False
        self.pos = None
        self.prev = None
        self.v = {"cpu": 0, "ram": 0, "gpu": None}
        self.d = {}
        try:
            self.gpu = NVGpu()
        except OSError:
            self.gpu = None
        self.ctemp = next((f"/sys/class/hwmon/{h}/temp1_input" for h in os.listdir("/sys/class/hwmon")
                           if readf(f"/sys/class/hwmon/{h}/name") == "k10temp"), None)
        self.sample()
        GLib.timeout_add_seconds(2, self.sample)

    def sample(self):
        if not self.get_visible() and self.pos is not None:
            return True                                    # escondida (pantalla completa / juego): no medir
        try:
            f = [int(x) for x in readf("/proc/stat").split("\n")[0].split()[1:]]
            idle, total = f[3] + f[4], sum(f)
            if self.prev:
                di, dt = idle - self.prev[0], total - self.prev[1]
                self.v["cpu"] = round(100 * (1 - di / dt)) if dt else 0
            self.prev = (idle, total)
            mem = {l.split(":")[0]: int(l.split()[1]) for l in readf("/proc/meminfo").splitlines() if ":" in l}
            used = mem["MemTotal"] - mem["MemAvailable"]
            self.v["ram"] = round(100 * used / mem["MemTotal"])
            self.d["ram"] = (used / 1048576, mem["MemTotal"] / 1048576)
            if self.ctemp:
                self.d["ctemp"] = int(readf(self.ctemp, "0")) // 1000
            if self.gpu:
                g = self.gpu.read()
                self.v["gpu"] = g["util"]
                self.d["gtemp"] = g["temp"]
                self.d["vram"] = (g["vram_used"], g["vram_total"])
        except Exception:
            pass
        self.area.queue_draw()
        return True

    def set_hover(self, v):
        self.hover = v
        self.area.queue_draw()
        return False

    def follow(self, x, y, visible):
        if (x, y) != self.pos:
            self.pos = (x, y)
            self.move(x, y)
        if visible and not self.get_visible():
            self.show_all()
        elif not visible and self.get_visible():
            self.hide()

    def on_draw(self, w, cr):
        cr.set_operator(cairo.OPERATOR_SOURCE)
        cr.set_source_rgba(0, 0, 0, 0)
        cr.paint()
        cr.set_operator(cairo.OPERATOR_OVER)
        W, H = self.W, self.H
        rrect(cr, 0.5, 0.5, W - 1, H - 1, 20)
        col(cr, C["s1"], 0.82)
        cr.fill_preserve()
        col(cr, C["s2"])
        cr.set_line_width(1)
        cr.stroke()
        cols = [("CPU", self.v["cpu"]), ("RAM", self.v["ram"]), ("GPU", self.v["gpu"])]
        if self.hover:
            rt = self.d.get("ram", (0, 0))
            vr = self.d.get("vram", (None, None))
            det = [f"{self.d.get('ctemp', '–')}°C", f"{rt[0]:.1f}/{rt[1]:.0f}G",
                   f"{self.d.get('gtemp', '–')}°C" + (f" · {vr[0]}M" if vr[0] is not None else "")]
        cw = (W - 24) / 3
        for i, (lab, val) in enumerate(cols):
            cx = 12 + i * cw + cw / 2
            text(cr, lab, cx, 17, MONO, 7.5, C["grey"], 1, 1.5, "c")
            if self.hover:
                text(cr, det[i], cx, 35, SANS_M, 10, C["fg"], 1, 0, "c", cw - 4)
            else:
                hot = val is not None and val >= 85
                text(cr, "–" if val is None else f"{val}%", cx, 36, DOTS, 15, C["red"] if hot else C["fg"], 1, 0.5, "c")
            # barrita de uso debajo
            bw = cw - 22
            fill_rrect(cr, cx - bw / 2, H - 12, bw, 3, 1.5, C["s3"])
            if val:
                fill_rrect(cr, cx - bw / 2, H - 12, max(3, bw * min(val, 100) / 100), 3, 1.5,
                           C["red"] if val >= 85 else C["fg"])
        return True


# ── Isla de escritorios (abajo, a la izquierda) ─────────────────────────────
class WsPill(Gtk.Window):
    """escritorios en puntos, una fila por monitor (arriba el principal 1..5, abajo el secundario 6..10).
    En cada fila la píldora blanca marca el escritorio visible de ese monitor y viaja con animación;
    la del monitor con el foco brilla, la otra queda tenue. Clic = ir · rueda = anterior/siguiente."""
    H, STEP, PAD = DOCK_H, 24, 22
    ROWS = [(1, 5), (6, 10)]                           # escritorios fijos de cada monitor (config de i3)
    GAP = 18                                           # distancia vertical entre filas

    def __init__(self, app):
        super().__init__(type=Gtk.WindowType.POPUP)
        self.app = app
        with __import__("warnings").catch_warnings():
            __import__("warnings").simplefilter("ignore")
            self.set_wmclass("glyph-panel", "glyph-panel")
        self.set_title("glyph-ws")
        self.set_app_paintable(True)
        vis = self.get_screen().get_rgba_visual()
        if vis:
            self.set_visual(vis)
        self.area = Gtk.DrawingArea()
        self.area.connect("draw", self.on_draw)
        self.add(self.area)
        self.area.add_events(Gdk.EventMask.BUTTON_PRESS_MASK | Gdk.EventMask.POINTER_MOTION_MASK
                             | Gdk.EventMask.LEAVE_NOTIFY_MASK | Gdk.EventMask.SCROLL_MASK)
        self.area.connect("button-press-event", self.on_press)
        self.area.connect("motion-notify-event", self.on_motion)
        self.area.connect("leave-notify-event", lambda *a: self.set_hover(None))
        self.area.connect("scroll-event", self.on_scroll)
        self.rows = [[self.blank(n) for n in range(lo, hi + 1)] for lo, hi in self.ROWS[:1]]
        self.W = self.calc_w()
        self.set_size_request(self.W, self.H)
        self.hover = None
        self.pos = None
        self.pills = []                                # por fila: {x, frm, to, t0}
        self.anim = None
        threading.Thread(target=self.watch, daemon=True).start()

    @staticmethod
    def blank(n):
        return {"num": n, "exists": False, "focused": False, "visible": False, "urgent": False}

    def calc_w(self):
        n = max((len(r) for r in self.rows), default=1)
        return self.PAD * 2 + (n - 1) * self.STEP

    def row_y(self, i):
        n = len(self.rows)
        return self.H / 2 + (i - (n - 1) / 2) * self.GAP

    def watch(self):
        try:
            import i3ipc
        except ImportError:
            return

        def scan(c, e=None):
            try:
                outs = sorted((o for o in c.get_outputs() if o.active), key=lambda o: o.rect.x != BAR_OUTPUT_X)
                wss = [w for w in c.get_workspaces() if w.num > 0]
                rows = []
                for i, o in enumerate(outs[:len(self.ROWS)]):
                    lo, hi = self.ROWS[i]
                    seen = {w.num: {"num": w.num, "exists": True, "focused": w.focused,
                                    "visible": w.visible and w.output == o.name, "urgent": w.urgent}
                            for w in wss if w.output == o.name or lo <= w.num <= hi}
                    row = [seen.get(n, self.blank(n)) for n in range(lo, hi + 1)]
                    row += sorted((v for k, v in seen.items() if not lo <= k <= hi
                                   and not any(a <= k <= b for a, b in self.ROWS)), key=lambda v: v["num"])
                    rows.append(row)
            except Exception:
                return
            GLib.idle_add(self.set_rows, rows)
        while True:
            try:
                c = i3ipc.Connection()
                scan(c)
                c.on(i3ipc.Event.WORKSPACE, scan)
                c.on(i3ipc.Event.OUTPUT, scan)
                c.main()
            except Exception:
                pass
            time.sleep(3)

    def set_rows(self, rows):
        if rows == self.rows:
            return False
        self.rows = rows
        W = self.calc_w()
        if W != self.W:
            self.W = W
            self.set_size_request(W, self.H)
            self.resize(W, self.H)
            self.relayout_dock()
        while len(self.pills) < len(rows):
            self.pills.append({"x": None, "frm": None, "to": None, "t0": 0.0})
        del self.pills[len(rows):]
        now = time.monotonic()
        for i, row in enumerate(rows):
            tgt = self.target_x(row)
            pl = self.pills[i]
            if tgt is not None and tgt != pl["to"]:
                pl["frm"] = pl["x"] if pl["x"] is not None else tgt
                pl["to"], pl["t0"] = tgt, now
                if pl["x"] is None:
                    pl["x"] = tgt
                if not self.anim:
                    self.anim = self.area.add_tick_callback(self.step)
        self.area.queue_draw()
        return False

    def target_x(self, row):
        k = next((i for i, w in enumerate(row) if w["visible"]), None)
        return None if k is None else self.PAD + k * self.STEP

    def step(self, widget, clock):
        now, busy = time.monotonic(), False
        for pl in self.pills:
            if pl["to"] is None:
                continue
            p = min(1.0, (now - pl["t0"]) / 0.18)
            e = 1 - (1 - p) ** 3
            pl["x"] = pl["frm"] + (pl["to"] - pl["frm"]) * e
            busy |= p < 1
        self.area.queue_draw()
        if not busy:
            self.anim = None
            return False
        return True

    def relayout_dock(self):
        if getattr(self.app, "dock", None) is not None:
            self.app.dock.relayout()

    def follow(self, x, y, visible):
        if (x, y) != self.pos:
            self.pos = (x, y)
            self.move(x, y)
        if visible and not self.get_visible():
            self.show_all()
        elif not visible and self.get_visible():
            self.hide()

    def idx_at(self, x, y):
        if not self.rows:
            return None
        r = min(range(len(self.rows)), key=lambda i: abs(y - self.row_y(i)))
        k = round((x - self.PAD) / self.STEP)
        return (r, k) if 0 <= k < len(self.rows[r]) else None

    def set_hover(self, k):
        if k != self.hover:
            self.hover = k
            self.area.queue_draw()
        return False

    def on_motion(self, w, e):
        self.set_hover(self.idx_at(e.x, e.y))
        return True

    def on_press(self, w, e):
        k = self.idx_at(e.x, e.y)
        if k is not None and e.button == 1:
            run(f"i3-msg -q workspace number {self.rows[k[0]][k[1]]['num']}")
        return True

    def on_scroll(self, w, e):
        d = "prev" if e.direction == Gdk.ScrollDirection.UP else "next" if e.direction == Gdk.ScrollDirection.DOWN else None
        if d:
            run(f"{SCRIPTS}/ws-scroll.sh {d}")
        return True

    def on_draw(self, w, cr):
        cr.set_operator(cairo.OPERATOR_SOURCE)
        cr.set_source_rgba(0, 0, 0, 0)
        cr.paint()
        cr.set_operator(cairo.OPERATOR_OVER)
        W, H = self.W, self.H
        rrect(cr, 0.5, 0.5, W - 1, H - 1, 20)
        col(cr, C["s1"], 0.82)
        cr.fill_preserve()
        col(cr, C["s2"])
        cr.set_line_width(1)
        cr.stroke()
        now = time.monotonic()
        for r, row in enumerate(self.rows):
            cy = self.row_y(r)
            pl = self.pills[r] if r < len(self.pills) else None
            for i, ws in enumerate(row):
                x = self.PAD + i * self.STEP
                if pl and pl["x"] is not None and abs(x - pl["x"]) < 6:
                    continue                           # la píldora ocupa este hueco
                rad = 4.2 if self.hover == (r, i) else 3.2
                hexs = C["red"] if ws["urgent"] else (C["fg"] if ws["exists"] else C["mute"])
                dot(cr, x, cy, rad, hexs, 0.8 if ws["exists"] else 0.9)
            pl = self.pills[r] if r < len(self.pills) else None
            if pl and pl["x"] is not None:
                span = abs((pl["to"] or 0) - (pl["frm"] or 0))
                p = min(1.0, (now - pl["t0"]) / 0.18)
                wd = 22 + min(span, 3 * self.STEP) * 0.35 * math.sin(math.pi * p)   # se estira a mitad de camino
                foc = any(w_["visible"] and w_["focused"] for w_ in row)
                # sólida siempre: primero el fondo de la isla (tapa el punto de debajo), luego el color
                fill_rrect(cr, pl["x"] - wd / 2 - 1, cy - 4.2, wd + 2, 8.4, 4.2, C["s1"], 1)
                fill_rrect(cr, pl["x"] - wd / 2, cy - 3.2, wd, 6.4, 3.2, C["fg"], 1 if foc else 0.42)
        return True


# ── Isla de estado (abajo, a la derecha): bandeja de apps + volumen, red, idioma… ─
class StatusPill(Gtk.Window):
    """bandeja de iconos (stalonetray, colocada encima) y los iconos de estado que tenía la barra.
    Cada icono: clic izquierdo = acción · derecho = secundaria · rueda (volumen) = subir/bajar."""
    H, CELL, PAD = DOCK_H, 34, 14
    TRAY_SLOT = 28
    TRAY_CONF = f"{HOME}/.config/glyph/stalonetrayrc"

    def __init__(self, app):
        super().__init__(type=Gtk.WindowType.POPUP)
        self.app = app
        with __import__("warnings").catch_warnings():
            __import__("warnings").simplefilter("ignore")
            self.set_wmclass("glyph-panel", "glyph-panel")
        self.set_title("glyph-status")
        self.set_app_paintable(True)
        vis = self.get_screen().get_rgba_visual()
        if vis:
            self.set_visual(vis)
        self.area = Gtk.DrawingArea()
        self.area.connect("draw", self.on_draw)
        self.add(self.area)
        self.area.add_events(Gdk.EventMask.BUTTON_PRESS_MASK | Gdk.EventMask.POINTER_MOTION_MASK
                             | Gdk.EventMask.LEAVE_NOTIFY_MASK | Gdk.EventMask.SCROLL_MASK)
        self.area.connect("button-press-event", self.on_press)
        self.area.connect("motion-notify-event", self.on_motion)
        self.area.connect("leave-notify-event", lambda *a: self.set_hover(None))
        self.area.connect("scroll-event", self.on_scroll)
        self.tray_n = 0
        self.items, self.cells = [], []
        self.hover = None
        self.pos = None
        self.d = {"vol": (0, False), "net": (False, False), "kb": "", "prof": "", "dnd": False, "nn": 0,
                  "bt": None}
        self.W = 200
        self.set_size_request(self.W, self.H)
        self.tray_last = 0.0
        self.sample(force=True)
        GLib.timeout_add_seconds(2, self.sample)

    # datos (como los leía la barra)
    def sample(self, force=False):
        if not force and not self.get_visible() and self.pos is not None:
            return True
        old = dict(self.d)
        try:
            iv = getattr(getattr(self.app, "island", None), "vol", None)   # la isla lo recibe por eventos
            if iv:
                self.d["vol"] = iv
            else:
                v = sh("pactl get-sink-volume @DEFAULT_SINK@")
                m = _re.search(r"(\d+)%", v)
                self.d["vol"] = (int(m.group(1)) if m else 0, sh("pactl get-sink-mute @DEFAULT_SINK@").endswith("yes"))
            up, wifi = False, False
            for i in os.listdir("/sys/class/net"):
                if i != "lo" and readf(f"/sys/class/net/{i}/operstate") == "up":
                    up = True
                    wifi = wifi or i.startswith("wl")
            self.d["net"] = (up, wifi)
            names = (_re.search(r"layout:\s*(\S+)", sh("setxkbmap -query")) or [None, "us"])[1].split(",")
            mask = int((_re.search(r"LED mask:\s*(\w+)", sh("xset -q")) or [None, "0"])[1], 16)
            self.d["kb"] = (names[1] if (mask & 0x1000) and len(names) > 1 else names[0]).upper()
            self.d["prof"] = power_profile()
            self.d["dnd"] = sh("dunstctl is-paused") == "true"
            try:
                self.d["nn"] = int(sh("dunstctl count history") or 0)
            except ValueError:
                self.d["nn"] = 0
            if os.path.isdir("/sys/class/bluetooth") and any(x.startswith("hci") for x in os.listdir("/sys/class/bluetooth")):
                self.d["bt"] = "Powered: yes" in sh("bluetoothctl show")
            else:
                self.d["bt"] = None
        except Exception:
            pass
        self.check_tray()
        if self.d != old or force:                  # sin cambios: no rehacer ni redibujar nada
            self.build()
            self.area.queue_draw()
        return True

    def check_tray(self):
        """revive la bandeja si se cerró, mide cuántos iconos tiene y la coloca dentro de la isla"""
        now = time.monotonic()
        if now - self.tray_last < 4:
            return
        self.tray_last = now
        if not sh("pgrep -x stalonetray"):
            run(f"stalonetray -c {self.TRAY_CONF}")
            return
        g = sh("xdotool search --classname stalonetray getwindowgeometry 2>/dev/null")
        m = _re.search(r"Geometry:\s*(\d+)x(\d+)", g)
        n = max(0, (int(m.group(1)) + 2) // self.TRAY_SLOT) if m else 0
        pm = _re.search(r"Position:\s*(-?\d+),(-?\d+)", g)
        self.tray_real = (int(pm.group(1)), int(pm.group(2))) if pm else None   # dónde está de verdad
        if n != self.tray_n:
            self.tray_n = n
            self.build()
            self.relayout_dock()
        self.place_tray()

    def place_tray(self):
        if self.pos is None or not self.tray_n:
            return
        x, y = self.pos[0] + self.PAD, self.pos[1] + (self.H - self.TRAY_SLOT) // 2
        # se compara con la posición real: al crecer o encoger, la bandeja se desplaza sola
        if getattr(self, "tray_real", None) != (x, y) or getattr(self, "tray_at", None) != (x, y):
            self.tray_at = self.tray_real = (x, y)
            run(f"i3-msg -q '[class=\"stalonetray\"] move position {x} px {y} px'")

    def build(self):
        vol, mute = self.d["vol"]
        up, wifi = self.d["net"]
        it = []
        it.append({"cp": 0xF009B if self.d["dnd"] else 0xF009A, "badge": (not self.d["dnd"] and self.d["nn"] > 0),
                   "act": {1: "glyph-python ~/.config/glyph/panels.py quick", 3: "dunstctl set-paused toggle"}})
        p = self.d["prof"]
        if p:
            nxt = {"power-saver": "balanced", "balanced": "performance"}.get(p, "power-saver")
            it.append({"cp": 0xF0E7 if p == "performance" else 0xF032A if p == "power-saver" else 0xF140B,
                       "act": {1: f"powerprofilesctl set {nxt}"}})
        it.append({"cp": (0xF05A9 if up else 0xF05AA) if wifi else (0xF0200 if up else 0xF0202), "warn": not up,
                   "act": {1: "nm-connection-editor", 3: "kitty --class nmtui -e nmtui"}})
        if self.d["bt"] is not None:
            it.append({"cp": 0xF00AF if self.d["bt"] else 0xF00B2, "act": {1: "blueman-manager"}})
        it.append({"text": self.d["kb"] or "US", "act": {1: "glyph-python ~/.config/glyph/panels.py prefs"}})
        it.append({"cp": 0xF075F if mute else 0xF057F if vol < 34 else 0xF0580 if vol < 67 else 0xF057E,
                   "dim": mute, "label": None if mute else str(vol),
                   "act": {1: f"{SCRIPTS}/osd.sh vol mute", 3: "pavucontrol"},
                   "scroll": (f"{SCRIPTS}/osd.sh vol up", f"{SCRIPTS}/osd.sh vol down")})
        it.append({"cp": 0xF0425, "act": {1: f"{SCRIPTS}/power.sh", 3: f"{SCRIPTS}/lock.sh"}})
        self.items = it
        tray_w = self.tray_n * self.TRAY_SLOT
        W = self.PAD + tray_w + (10 if tray_w else 0) + len(it) * self.CELL + self.PAD - 6
        if W != self.W:
            self.W = W
            self.set_size_request(W, self.H)
            self.resize(W, self.H)
            self.relayout_dock()

    def relayout_dock(self):
        if getattr(self.app, "dock", None) is not None:
            self.app.dock.relayout()

    def follow(self, x, y, visible):
        if (x, y) != self.pos:
            self.pos = (x, y)
            self.move(x, y)
            self.place_tray()
        if visible and not self.get_visible():
            self.show_all()
        elif not visible and self.get_visible():
            self.hide()

    def update_shape(self, ty, tw):
        """los clics en la zona de la bandeja pasan a la bandeja (no a la isla)"""
        key = (self.W, ty, tw)
        if getattr(self, "_shape", None) == key:
            return
        self._shape = key
        try:
            r = cairo.Region(cairo.RectangleInt(0, 0, self.W, self.H))
            if tw:
                r.subtract(cairo.RectangleInt(self.PAD, ty, tw, self.TRAY_SLOT))
            self.input_shape_combine_region(r)
        except Exception:
            pass

    def cell_at(self, x):
        return next((i for i, (x1, x2) in enumerate(self.cells) if x1 <= x <= x2), None)

    def set_hover(self, i):
        if i != self.hover:
            self.hover = i
            self.area.queue_draw()
        return False

    def on_motion(self, w, e):
        self.set_hover(self.cell_at(e.x))
        return True

    def after_action(self):
        GLib.timeout_add(300, lambda: (self.sample(force=True), False)[1])

    def on_press(self, w, e):
        i = self.cell_at(e.x)
        if i is None:
            return True
        cmd = self.items[i]["act"].get(e.button)
        if cmd:
            run(cmd)
            self.after_action()
        return True

    def on_scroll(self, w, e):
        i = self.cell_at(e.x)
        if i is None or "scroll" not in self.items[i]:
            return True
        upc, downc = self.items[i]["scroll"]
        if e.direction == Gdk.ScrollDirection.UP:
            run(upc)
        elif e.direction == Gdk.ScrollDirection.DOWN:
            run(downc)
        self.after_action()
        return True

    def on_draw(self, w, cr):
        cr.set_operator(cairo.OPERATOR_SOURCE)
        cr.set_source_rgba(0, 0, 0, 0)
        cr.paint()
        cr.set_operator(cairo.OPERATOR_OVER)
        W, H = self.W, self.H
        rrect(cr, 0.5, 0.5, W - 1, H - 1, 20)
        col(cr, C["s1"], 0.82)
        cr.fill_preserve()
        col(cr, C["s2"])
        cr.set_line_width(1)
        cr.stroke()
        cy = H / 2
        ty = (H - self.TRAY_SLOT) // 2
        tw = self.tray_n * self.TRAY_SLOT
        if self.tray_n:
            # hueco transparente donde va la bandeja: la isla queda encima de las ventanas normales
            # y taparía sus iconos; la bandeja tiene su propio fondo del mismo tono
            cr.set_operator(cairo.OPERATOR_CLEAR)
            cr.rectangle(self.PAD, ty, tw, self.TRAY_SLOT)
            cr.fill()
            cr.set_operator(cairo.OPERATOR_OVER)
        self.update_shape(ty, tw)
        x = self.PAD + tw
        if self.tray_n:                                    # separador entre la bandeja y los iconos
            fill_rrect(cr, x + 4, cy - 10, 1, 20, 0.5, C["s3"])
            x += 10
        self.cells = []
        for i, it in enumerate(self.items):
            cx = x + self.CELL / 2
            hov = i == self.hover
            if hov:
                dot(cr, cx, cy, 15, C["s2"])
            hexs = C["red"] if it.get("warn") else (C["mute"] if it.get("dim") and not hov else
                                                    (C["fg"] if hov else C["grey"]))
            if "text" in it:
                text(cr, it["text"], cx, cy + 4, MONO, 10, hexs, 1, 1, "c")
            elif hov and it.get("label"):
                text(cr, it["label"], cx, cy + 4, MONO, 11, C["fg"], 1, 0, "c")
            else:
                font(cr, ICON, 16)
                ex = cr.text_extents(chr(it["cp"]))
                col(cr, hexs)
                cr.move_to(cx - (ex.x_bearing + ex.width / 2), cy - (ex.y_bearing + ex.height / 2))
                cr.show_text(chr(it["cp"]))
            if it.get("badge"):
                dot(cr, cx + 8, cy - 9, 3, C["red"])
            self.cells.append((x, x + self.CELL))
            x += self.CELL
        return True


# ── Isla del clima (a la derecha del dock) ──────────────────────────────────
class WeatherPill(Gtk.Window):
    """clima actual junto al dock: icono, temperatura y estado; al pasar el ratón, mín/máx y sensación.
    Clic = pronóstico completo (wttr.in) en el navegador. Los datos los trae ~/.config/conky/glyph/weather.sh (wttr.in, 15 min)."""
    W, H = 150, DOCK_H

    def __init__(self, app):
        super().__init__(type=Gtk.WindowType.POPUP)
        self.app = app
        with __import__("warnings").catch_warnings():
            __import__("warnings").simplefilter("ignore")
            self.set_wmclass("glyph-panel", "glyph-panel")
        self.set_title("glyph-weather")
        self.set_app_paintable(True)
        vis = self.get_screen().get_rgba_visual()
        if vis:
            self.set_visual(vis)
        self.area = Gtk.DrawingArea()
        self.area.connect("draw", self.on_draw)
        self.add(self.area)
        self.area.add_events(Gdk.EventMask.BUTTON_PRESS_MASK | Gdk.EventMask.ENTER_NOTIFY_MASK
                             | Gdk.EventMask.LEAVE_NOTIFY_MASK)
        self.area.connect("button-press-event", lambda *a: (run("xdg-open https://wttr.in/?lang=es"), True)[1])
        self.area.connect("enter-notify-event", lambda *a: self.set_hover(True))
        self.area.connect("leave-notify-event", lambda *a: self.set_hover(False))
        self.set_size_request(self.W, self.H)
        self.hover = False
        self.cur, self.today = {}, {}
        self.pos = None
        self.load()
        GLib.timeout_add_seconds(600, self.refresh_data)
        GLib.idle_add(lambda: (self.refresh_data(), False)[1])     # una sola vez al iniciar

    def refresh_data(self):
        """pide datos nuevos en segundo plano (el script solo descarga si la caché tiene más de 15 min)"""
        def work():
            sh(f"{HOME}/.config/conky/glyph/weather.sh", timeout=15)
            GLib.idle_add(lambda: (self.load(), self.area.queue_draw(), False)[2])
        threading.Thread(target=work, daemon=True).start()
        return True

    def load(self):
        try:
            with open(f"{CACHE}/weather.json") as f:
                d = json.load(f)
            self.cur = (d.get("current_condition") or [{}])[0]
            self.today = (d.get("weather") or [{}])[0]
        except (OSError, ValueError):
            self.cur, self.today = {}, {}

    def set_hover(self, v):
        self.hover = v
        self.area.queue_draw()
        return False

    def follow(self, x, y, visible):
        """se coloca a la derecha del dock (lo llama el dock cada vez que cambia de tamaño)"""
        if (x, y) != self.pos:
            self.pos = (x, y)
            self.move(x, y)
        if visible and not self.get_visible():
            self.show_all()
        elif not visible and self.get_visible():
            self.hide()

    def on_draw(self, w, cr):
        cr.set_operator(cairo.OPERATOR_SOURCE)
        cr.set_source_rgba(0, 0, 0, 0)
        cr.paint()
        cr.set_operator(cairo.OPERATOR_OVER)
        W, H = self.W, self.H
        rrect(cr, 0.5, 0.5, W - 1, H - 1, 20)
        col(cr, C["s1"], 0.82)                     # mismo fondo que el dock y la barra
        cr.fill_preserve()
        col(cr, C["s2"])
        cr.set_line_width(1)
        cr.stroke()
        cy = H / 2
        if not self.cur:
            text(cr, "SIN DATOS", W / 2, cy + 4, MONO, 9, C["grey"], 1, 2, "c")
            return True
        cp = weather_icon(self.cur.get("weatherCode"))
        dot(cr, 30, cy, 20, C["s3"] if self.hover else C["s2"])
        font(cr, ICON, 20)
        e = cr.text_extents(chr(cp))
        col(cr, C["fg"])
        cr.move_to(30 - (e.x_bearing + e.width / 2), cy - (e.y_bearing + e.height / 2))
        cr.show_text(chr(cp))
        if self.hover:                             # mín / máx y sensación térmica
            text(cr, f"{self.today.get('mintempC', '–')}° / {self.today.get('maxtempC', '–')}°", 60, cy - 1,
                 SANS_M, 13, C["fg"], 1, 0, "l", W - 70)
            text(cr, f"SE SIENTE {self.cur.get('FeelsLikeC', '–')}°", 60, cy + 15, MONO, 7.5, C["grey"], 1, 1, "l", W - 66)
        else:
            text(cr, f"{self.cur.get('temp_C', '–')}°", 60, cy + 3, DOTS, 22, C["fg"], 1, 1)
            desc = ((self.cur.get("lang_es") or [{}])[0].get("value") or "")
            text(cr, up(desc), 60, cy + 17, MONO, 7.5, C["grey"], 1, 1.2, "l", W - 70)
        return True


# ── Isla (píldora arriba al centro del monitor de la barra) ─────────────────
ISLAND_TOP, ISLAND_H = 6, 32          # bar-gaps.py deja hueco arriba para esto (ISLAND_BOTTOM allí)
I_MUSIC, I_PHONE, I_COFFEE, I_BELL_OFF = 0xF075A, 0xF011C, 0xF0176, 0xF009B
I_VOL, I_VOL_OFF = 0xF057E, 0xF0581


def _die_with_parent():
    """preexec para hijos de larga vida (playerctl -F, pactl subscribe): mueren si el proceso de paneles muere"""
    try:
        import ctypes
        ctypes.CDLL("libc.so.6").prctl(1, 15)        # PR_SET_PDEATHSIG = 1, SIGTERM = 15
    except Exception:
        pass


class Island(Gtk.Window):
    """Siempre visible (pequeña). Crece con animación al cambiar canción o volumen y al pasar el ratón.
    Solo se redibuja cuando algo cambia o mientras se anima: en reposo no gasta nada.
    Se esconde si hay una ventana en pantalla completa en su monitor (vídeos, juegos) o en modo juego."""
    WMAX, HMAX = 760, 320
    OPEN_W, OPEN_H = 660, 300                  # vista ampliada (clic): calendario + hora + música + accesos

    def __init__(self, app):
        super().__init__(type=Gtk.WindowType.POPUP)
        self.app = app
        with __import__("warnings").catch_warnings():
            __import__("warnings").simplefilter("ignore")
            self.set_wmclass("glyph-panel", "glyph-panel")      # picom: sin sombra ni esquinas
        self.set_title("glyph-island")
        self.set_app_paintable(True)
        vis = self.get_screen().get_rgba_visual()
        if vis:
            self.set_visual(vis)
        self.area = Gtk.DrawingArea()
        self.area.connect("draw", self.on_draw)
        self.add(self.area)
        self.set_size_request(self.WMAX, self.HMAX)
        self.area.add_events(Gdk.EventMask.BUTTON_PRESS_MASK | Gdk.EventMask.POINTER_MOTION_MASK
                             | Gdk.EventMask.LEAVE_NOTIFY_MASK | Gdk.EventMask.ENTER_NOTIFY_MASK
                             | Gdk.EventMask.SCROLL_MASK)
        self.area.connect("button-press-event", self.on_press)
        self.area.connect("scroll-event", self.on_scroll)
        self.area.connect("motion-notify-event", self.on_motion)
        # al cambiar de tamaño la forma de la ventana, X manda "salida" aunque el ratón siga encima:
        # se comprueba dónde está realmente el puntero antes de encogerse
        self.area.connect("leave-notify-event", lambda *a: GLib.timeout_add(80, self.check_pointer))
        self.area.connect("enter-notify-event", lambda *a: GLib.timeout_add(10, self.check_pointer))
        self.mcr = cairo.Context(cairo.ImageSurface(cairo.FORMAT_ARGB32, 1, 1))   # para medir textos
        self.cur = [120.0, float(ISLAND_H)]
        self.anim_from, self.anim_to, self.anim_t0 = (120.0, float(ISLAND_H)), None, 0.0
        self.live_last = 0.0
        self.length, self.pos, self.pos_t = 0, 0, 0.0
        self.lyrics, self.lyr_key, self.lyr_idx, self.lyr_t = None, None, -1, 0.0
        self.live = None
        self.wave_rect, self.wave_lyr = None, None
        self.music = {"status": "", "artist": "", "title": "", "art": ""}
        self.art, self.art_url, self.scaled = None, None, {}
        self.notif, self.nq, self.notif_timer = None, [], None
        self.flash, self.flash_timer = None, None
        self.hover = False
        self.opened, self.cal_off, self.close_timer = False, 0, None
        self.fullscreen = False
        self.game = False
        self.ind = {"rec": None, "relay": False, "caf": False, "dnd": False}
        self.vol = None
        self.anim = None
        self.zones = []
        self.rec_timer = None
        self.place()
        self.show_all()
        self.update_shape()
        self.start_player()
        self.start_pactl()
        self.setup_fifo()
        self.poll()
        GLib.timeout_add_seconds(3, self.poll)
        self.minute_tick()
        threading.Thread(target=self.watch_i3, daemon=True).start()

    # ── posición ──
    def monitor_geo(self):
        disp = Gdk.Display.get_default()
        return disp.get_monitor_at_point(BAR_OUTPUT_X + 1, 1).get_geometry()

    def place(self):
        g = self.monitor_geo()
        self.move(g.x + (g.width - self.WMAX) // 2, g.y + ISLAND_TOP)

    def pill_rect(self):
        w, h = self.cur
        return (self.WMAX - w) / 2, 0, w, h

    def update_shape(self, w=None, h=None):
        """solo la píldora recibe el ratón: el resto de la ventana (transparente) deja pasar los clics"""
        x, y, cw, ch = self.pill_rect()
        w, h = w or cw, h or ch
        x = (self.WMAX - w) / 2
        try:
            self.input_shape_combine_region(cairo.Region(cairo.RectangleInt(int(x), int(y), int(w) + 1, int(h) + 1)))
        except Exception:
            pass

    # ── qué mostrar ──
    def mode(self):
        if self.flash and self.flash[0] == "vol":
            return "vol"
        if self.opened:
            return "open"
        if self.notif:
            return "notif"
        if self.hover:
            return "hover_music" if self.music["title"] else "hover"
        if self.flash and self.flash[0] == "track":
            return "track"
        return "idle"

    def compact_icons(self):
        """indicadores pequeños de la isla compacta (grabación, AudioRelay, cafeína, no molestar)"""
        it = []
        if self.ind["rec"]:
            it.append(("rec", time.strftime("%M:%S", time.gmtime(time.time() - self.ind["rec"]))))
        if self.ind["relay"]:
            it.append(("icon", I_PHONE))
        if self.ind["caf"]:
            it.append(("icon", I_COFFEE))
        if self.ind["dnd"]:
            it.append(("icon", I_BELL_OFF))
        return it

    def icons_w(self, items):
        w = 0
        for k, v in items:
            if k == "rec":
                font(self.mcr, MONO, 10)
                w += 16 + width(self.mcr, v, 1) + 10
            else:
                w += 22
        return w

    def playing(self):
        return bool(self.music["title"]) and self.music["status"] == "Playing"

    def target(self):
        m = self.mode()
        if m == "vol":
            return 300, 44
        if m == "open":
            return self.OPEN_W, self.OPEN_H
        if m == "notif":
            return 440, 80
        if m == "track":
            return 380, 64
        if m == "hover_music":
            return (480, 240) if self.lyrics else (440, 162)
        if m == "hover":
            return 260, 44
        icons = self.icons_w(self.compact_icons())
        clock = self.clock_w()
        if self.music["title"]:
            font(self.mcr, SANS_M, 11.5)
            tw = min(width(self.mcr, self.music["title"]), 190)
            if self.lyrics:                                   # título + letra: ancho fijo (no baila con cada línea)
                tw = min(tw, 160) + 22 + 330
            return int(4 + 26 + 12 + tw + 14 + 18 + 12 + clock + 16 + icons), ISLAND_H
        return int(22 + clock + (12 + icons if icons else 0) + 22), ISLAND_H

    def clock_str(self):
        return clock_text()

    def clock_w(self):
        font(self.mcr, SANS_M, 12)
        return width(self.mcr, self.clock_str())

    ANIM_DUR = 0.32

    def refresh(self):
        """algo cambió: animar hacia el nuevo tamaño (o solo redibujar si no cambia)"""
        tgt = self.target()
        if tgt != self.anim_to:
            self.anim_from = tuple(self.cur)
            self.anim_to = tgt
            self.anim_t0 = time.monotonic()
            # durante la animación la zona del ratón cubre el tamaño mayor (no se toca en cada cuadro)
            self.update_shape(max(self.anim_from[0], tgt[0]), max(self.anim_from[1], tgt[1]))
            if not self.anim:
                self.anim = self.area.add_tick_callback(self.step)
        self.ensure_live()
        self.redraw()

    def redraw(self):
        """redibujar solo la parte que ocupa la píldora (antes y después), no toda la ventana"""
        w = max(self.cur[0], self.anim_to[0] if self.anim_to else 0)
        h = max(self.cur[1], self.anim_to[1] if self.anim_to else 0)
        self.area.queue_draw_area(int((self.WMAX - w) / 2) - 2, 0, int(w) + 4, int(h) + 4)

    def step(self, widget, clock):
        p = min(1.0, (time.monotonic() - self.anim_t0) / self.ANIM_DUR)
        # ease-out con un rebote muy pequeño al final (curva "back")
        c = 1.25
        e = 1 + (c + 1) * (p - 1) ** 3 + c * (p - 1) ** 2
        old = (self.cur[0], self.cur[1])
        for i in (0, 1):
            self.cur[i] = self.anim_from[i] + (self.anim_to[i] - self.anim_from[i]) * e
        w = max(old[0], self.cur[0]) + 6
        h = max(old[1], self.cur[1]) + 6
        self.area.queue_draw_area(int((self.WMAX - w) / 2), 0, int(w) + 2, int(h) + 2)
        if p >= 1:
            self.cur = [float(self.anim_to[0]), float(self.anim_to[1])]
            self.update_shape()
            self.anim = None
            self.redraw()
            return False
        return True

    # animación en vivo (onda de la música, progreso, cuenta atrás): ~30 fps, solo la píldora,
    # solo mientras haga falta y la isla se vea
    def needs_live(self):
        if not self.get_visible():
            return False
        m = self.mode()
        return m in ("notif", "hover_music") or (self.playing() and m in ("idle", "track", "open"))

    def ensure_live(self):
        if self.needs_live() and not self.live:
            self.live = self.area.add_tick_callback(self.live_tick)

    def live_tick(self, widget, clock):
        if not self.needs_live():
            self.live = None
            self.redraw()
            return False
        now = time.monotonic()
        if now - self.live_last < 0.033:
            return True
        self.live_last = now
        lyr = self.lyrics and self.playing()
        # en la isla compacta solo se mueve la onda: redibujar ese trocito (salvo al cambiar la línea de la letra)
        if (self.mode() == "idle" and not self.anim and self.wave_rect
                and (not lyr or (self.lyric_idx() == self.wave_lyr and now - self.lyr_t > 0.4))):
            if lyr and now - self.pos_t > 2:
                try:
                    self.pos = float(sh(f"playerctl -p {_shq(self.pctl())} position") or 0)
                except ValueError:
                    self.pos = 0
                self.pos_t = time.monotonic()
            x0, y0, x1, y1 = self.wave_rect
            self.area.queue_draw_area(int(x0), int(y0), int(x1 - x0) + 1, int(y1 - y0) + 1)
            return True
        if (self.mode() == "hover_music" or lyr) and now - self.pos_t > (1 if self.mode() == "hover_music" else 2):
            try:
                self.pos = float(sh(f"playerctl -p {_shq(self.pctl())} position") or 0)
            except ValueError:
                self.pos = 0
            self.pos_t = time.monotonic()
        if not self.anim:
            self.redraw()
        return True

    def show_flash(self, kind, secs, data=None):
        self.flash = (kind, data)
        if self.flash_timer:
            GLib.source_remove(self.flash_timer)
        self.flash_timer = GLib.timeout_add(int(secs * 1000), self.end_flash)
        self.refresh()

    def end_flash(self):
        self.flash, self.flash_timer = None, None
        self.refresh()
        return False

    def set_hover(self, v):
        if v != self.hover:
            self.hover = v
            if self.opened:                           # al salir de la vista ampliada, se cierra (con margen)
                if self.close_timer:
                    GLib.source_remove(self.close_timer)
                    self.close_timer = None
                if not v:
                    self.close_timer = GLib.timeout_add(700, self.auto_close)
            self.refresh()
        return False

    def auto_close(self):
        self.close_timer = None
        if not self.hover:
            self.set_open(False)
        return False

    def set_open(self, v):
        if v == self.opened:
            return
        self.opened, self.cal_off = v, 0
        if self.close_timer:
            GLib.source_remove(self.close_timer)
            self.close_timer = None
        if v:
            self.pos_t = 0
        self.refresh()

    def cal_move(self, d):
        self.cal_off += d
        self.redraw()

    def update_visibility(self):
        hide = self.fullscreen or self.game or getattr(self.app, "locked", False)
        if hide and self.get_visible():
            self.opened = False
            self.hide()
        elif not hide and not self.get_visible():
            self.place()
            self.show_all()
            self.update_shape()

    # ── fuentes de datos (por eventos, sin sondeo continuo) ──
    def start_player(self):
        try:
            p = subprocess.Popen(["playerctl", "-F", "metadata", "--format",
                                  "{{status}}\t{{artist}}\t{{title}}\t{{mpris:artUrl}}\t{{mpris:length}}\t{{playerInstance}}"],
                                 stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, bufsize=1,
                                 preexec_fn=_die_with_parent)
        except OSError:
            return
        self.first_meta = True
        GLib.io_add_watch(p.stdout, GLib.PRIORITY_DEFAULT, GLib.IO_IN | GLib.IO_HUP, self.on_player, p)

    def on_player(self, src, cond, p):
        if cond & GLib.IO_HUP:
            GLib.timeout_add_seconds(5, lambda: (self.start_player(), False)[1])
            return False
        line = src.readline()
        if not line:
            return True
        parts = (line.rstrip("\n").split("\t") + ["", "", "", "", "", ""])[:6]
        status, artist, title, art, length, inst = parts
        if inst and inst != getattr(self, "player", ""):
            self.player, self.pos_t = inst, 0                 # otro reproductor: releer su posición
        try:
            self.length = int(length) / 1e6
        except ValueError:
            self.length = 0
        changed = title and title != self.music["title"]
        self.music = {"status": status, "artist": artist, "title": title, "art": art}
        key = (artist, title)
        if title and key != self.lyr_key:
            self.lyr_key, self.lyrics, self.lyr_idx = key, None, -1
            self.pos, self.pos_t = 0, time.monotonic()
            threading.Thread(target=self.load_lyrics_bg, args=(artist, title, self.length), daemon=True).start()
        if status != self.music.get("_st"):
            self.pos_t = 0                                    # al pausar/reanudar, releer la posición
        if art != self.art_url:
            self.art_url = art
            self.art, self.scaled = None, {}
            if art:
                threading.Thread(target=self.load_art_bg, args=(art,), daemon=True).start()
        if changed and status == "Playing" and not self.first_meta:
            self.show_flash("track", 3.5)
        self.first_meta = False
        self.refresh()
        return True

    def load_art_bg(self, url):
        """portada del álbum (archivo local o URL) en un hilo, para no congelar la isla"""
        try:
            if url.startswith("file://"):
                pb = GdkPixbuf.Pixbuf.new_from_file(urllib.parse.unquote(url[7:]))
            else:
                raw = urllib.request.urlopen(url, timeout=5).read()
                loader = GdkPixbuf.PixbufLoader()
                loader.write(raw)
                loader.close()
                pb = loader.get_pixbuf()
            side = min(pb.get_width(), pb.get_height())           # recorte cuadrado al centro
            pb = pb.new_subpixbuf((pb.get_width() - side) // 2, (pb.get_height() - side) // 2, side, side)
            pb = pb.scale_simple(192, 192, GdkPixbuf.InterpType.HYPER)
        except Exception:
            return

        def done():
            if url == self.art_url:
                self.art, self.scaled = pb, {}
                self.refresh()
            return False
        GLib.idle_add(done)

    # ── letras sincronizadas (LRCLIB, gratis y sin cuenta; se guardan en ~/.cache/glyph/lyrics) ──
    @staticmethod
    def clean_song(artist, title):
        t = _re.sub(r"\s*[\(\[][^\)\]]*(official|video|audio|lyric|letra|visualizer|remaster|hd|4k|mv|clip)[^\)\]]*[\)\]]",
                    "", title, flags=_re.I)
        t = _re.sub(r"\s*(ft\.|feat\.|featuring)\s.*$", "", t, flags=_re.I).strip()
        a = (artist or "").replace(" - Topic", "").strip()
        if (not a or a.lower().endswith("vevo")) and " - " in t:       # «Artista - Canción» en títulos de YouTube
            a, t = [x.strip() for x in t.split(" - ", 1)]
        a = _re.sub(r"\s*(,|&| x | y ).*$", "", a, flags=_re.I).strip()  # primer artista
        return a, t

    def load_lyrics_bg(self, artist, title, length):
        import hashlib
        a, t = self.clean_song(artist, title)
        cdir = f"{CACHE}/lyrics"
        os.makedirs(cdir, exist_ok=True)
        cfile = f"{cdir}/{hashlib.md5(f'{a}|{t}'.lower().encode()).hexdigest()}.json"
        lines = None
        try:
            with open(cfile) as f:
                lines = json.load(f)
        except (OSError, ValueError):
            q = urllib.parse.urlencode
            ua = {"User-Agent": "glyph-island/1.0 (lyrics)"}
            synced = None
            try:
                params = {"artist_name": a, "track_name": t}
                if length:
                    params["duration"] = int(length)
                req = urllib.request.Request("https://lrclib.net/api/get?" + q(params), headers=ua)
                synced = json.loads(urllib.request.urlopen(req, timeout=6).read()).get("syncedLyrics")
            except Exception:
                synced = None
            if not synced:
                try:
                    req = urllib.request.Request("https://lrclib.net/api/search?" + q({"track_name": t, "artist_name": a}),
                                                 headers=ua)
                    res = json.loads(urllib.request.urlopen(req, timeout=6).read())
                    res = [r for r in res if r.get("syncedLyrics")]
                    if length:
                        res.sort(key=lambda r: abs((r.get("duration") or 0) - length))
                    synced = res[0]["syncedLyrics"] if res else None
                except Exception:
                    synced = None
            lines = []
            for ln in (synced or "").splitlines():
                m = _re.match(r"\[(\d+):(\d+(?:\.\d+)?)\](.*)", ln)
                if m:
                    lines.append([int(m.group(1)) * 60 + float(m.group(2)), m.group(3).strip()])
            try:
                with open(cfile, "w") as f:
                    json.dump(lines, f)
            except OSError:
                pass

        def done():
            if (artist, title) == self.lyr_key:
                self.lyrics = lines or None
                self.refresh()
            return False
        GLib.idle_add(done)

    def pctl(self):
        """el reproductor que muestra la isla (si hay varios abiertos, los botones y la letra van a ese)"""
        return getattr(self, "player", "") or "%any"

    def cur_pos(self):
        pos = self.pos or 0
        if self.playing() and self.pos_t:
            pos += time.monotonic() - self.pos_t
        return pos

    def lyric_at(self, k):
        if not self.lyrics or k < 0 or k >= len(self.lyrics):
            return ""
        return self.lyrics[k][1] or "· · ·"

    def lyric_idx(self):
        """línea que se está cantando (y cuándo empezó, para el fundido)"""
        if not self.lyrics:
            return -1
        pos = self.cur_pos() + 0.25
        k = -1
        for i, (t, _) in enumerate(self.lyrics):
            if t <= pos:
                k = i
            else:
                break
        if k != self.lyr_idx:
            self.lyr_idx, self.lyr_t = k, time.monotonic()
        return k

    def img(self, cr, pb, x, y, size, radius, a=1.0):
        """imagen cuadrada con esquinas redondeadas (escalada una sola vez por tamaño)"""
        key = (id(pb), int(size))
        sc = self.scaled.get(key)
        if sc is None:
            sc = pb.scale_simple(int(size), int(size), GdkPixbuf.InterpType.BILINEAR)
            self.scaled[key] = sc
        cr.save()
        rrect(cr, x, y, size, size, radius)
        cr.clip()
        Gdk.cairo_set_source_pixbuf(cr, sc, x, y)
        cr.paint_with_alpha(a)
        cr.restore()

    def cover(self, cr, x, y, size, radius, a):
        """portada; si aún no hay, un cuadro oscuro con la nota musical"""
        if self.art:
            self.img(cr, self.art, x, y, size, radius, a)
        else:
            fill_rrect(cr, x, y, size, size, radius, C["s2"], a)
            icon(cr, I_MUSIC, x + size / 2, y + size / 2 + size * 0.18, size * 0.45, C["red"], a)

    # notificaciones: dunst las pasa por una FIFO (~/.config/glyph/island-notify.sh)
    def setup_fifo(self):
        import stat
        path = f"/tmp/glyph-island-{USER}.fifo"
        try:
            if os.path.exists(path) and not stat.S_ISFIFO(os.stat(path).st_mode):
                os.remove(path)
            if not os.path.exists(path):
                os.mkfifo(path, 0o600)
            fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
            self.fifo_keep = os.open(path, os.O_WRONLY | os.O_NONBLOCK)   # sin escritor, read daría EOF sin parar
        except OSError:
            return
        self.fifo_buf = b""
        GLib.io_add_watch(fd, GLib.PRIORITY_DEFAULT, GLib.IO_IN, self.on_fifo)

    def on_fifo(self, fd, cond):
        try:
            self.fifo_buf += os.read(fd, 65536)
        except (BlockingIOError, OSError):
            return True
        while b"\n" in self.fifo_buf:
            line, self.fifo_buf = self.fifo_buf.split(b"\n", 1)
            try:
                n = json.loads(line)
            except ValueError:
                continue
            n["body"] = _re.sub(r"<[^>]+>", "", n.get("body") or "").replace("\n", " ").strip()
            n["summary"] = _re.sub(r"<[^>]+>", "", n.get("summary") or "").strip()
            self.nq.append(n)
            if not self.notif:
                self.next_notif()
        return True

    def next_notif(self):
        if self.notif_timer:
            GLib.source_remove(self.notif_timer)
            self.notif_timer = None
        if not self.nq:
            self.notif = None
            self.refresh()
            return False
        n = self.nq.pop(0)
        n["pix"] = None
        ic = n.get("icon") or ""
        if ic and os.path.isfile(ic):
            try:
                n["pix"] = GdkPixbuf.Pixbuf.new_from_file_at_scale(ic, 88, 88, True)
            except GLib.Error:
                pass
        hay = f"{n.get('app', '')} {n.get('entry', '')}".lower()
        n["glyph"] = next((c for k, c in Dock.GLYPHS if k in hay), None)
        self.notif = n
        secs = 8 if (n.get("urgency") or "").upper() == "CRITICAL" else 5
        if self.nq:
            secs = 3                                  # hay más en cola: pasar más rápido
        n["t0"], n["dur"] = time.monotonic(), secs
        self.notif_timer = GLib.timeout_add(int(secs * 1000), self.end_notif)
        self.refresh()
        return False

    def end_notif(self):
        self.notif_timer = None
        if self.hover and self.notif:                 # con el ratón encima, se queda
            self.notif_timer = GLib.timeout_add(1500, self.end_notif)
            return False
        self.notif = None
        self.next_notif()
        return False

    def start_pactl(self):
        try:
            p = subprocess.Popen(["pactl", "subscribe"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                 text=True, bufsize=1, preexec_fn=_die_with_parent)
        except OSError:
            return
        self.vol_pending = None
        self.vol = self.read_vol()
        GLib.io_add_watch(p.stdout, GLib.PRIORITY_DEFAULT, GLib.IO_IN | GLib.IO_HUP, self.on_pactl, p)

    def on_pactl(self, src, cond, p):
        if cond & GLib.IO_HUP:
            GLib.timeout_add_seconds(5, lambda: (self.start_pactl(), False)[1])
            return False
        line = src.readline()
        if "on sink #" in line and "change" in line and not self.vol_pending:
            self.vol_pending = GLib.timeout_add(40, self.check_vol)
        return True

    def read_vol(self):
        v = sh("pactl get-sink-volume @DEFAULT_SINK@")
        m = sh("pactl get-sink-mute @DEFAULT_SINK@")
        try:
            pct = int(v.split("/")[1].strip().rstrip("%"))
        except (IndexError, ValueError):
            return None
        return pct, m.endswith("yes")

    def check_vol(self):
        self.vol_pending = None
        v = self.read_vol()
        if v and v != self.vol:
            self.vol = v
            self.show_flash("vol", 1.6)
            st = getattr(self.app, "status", None)
            if st is not None:
                st.sample(force=True)
        return False

    def poll(self):
        """cada 3 s, indicadores baratos (archivos y un par de consultas)"""
        old = dict(self.ind), self.game
        pidf = f"/tmp/glyph-rec-{USER}.pid"
        try:
            self.ind["rec"] = os.path.getmtime(pidf) if os.path.exists(pidf) else None
        except OSError:
            self.ind["rec"] = None
        self.ind["caf"] = os.path.exists(gp.CAFFEINE)
        self.ind["relay"] = bool(sh("pgrep -f '[a]udiorelay.jar'"))
        self.ind["dnd"] = sh("dunstctl is-paused") == "true"
        self.game = os.path.exists(f"/tmp/glyph-game-{USER}")
        if (dict(self.ind), self.game) != old:
            self.update_visibility()
            self.refresh()
        # mientras se graba, el contador avanza cada segundo
        if self.ind["rec"] and not self.rec_timer:
            self.rec_timer = GLib.timeout_add(1000, self.rec_tick)
        return True

    def minute_tick(self):
        """redibuja justo al cambiar el minuto (y se vuelve a programar)"""
        self.refresh()
        GLib.timeout_add(int((60 - time.time() % 60) * 1000) + 50, lambda: (self.minute_tick(), False)[1])
        return False

    def rec_tick(self):
        if not self.ind["rec"]:
            self.rec_timer = None
            return False
        self.refresh()
        return True

    def watch_i3(self):
        """pantalla completa en el monitor de la barra → esconder la isla (no estorba y picom puede
        dejar pasar el vídeo directo, sin componer)"""
        try:
            import i3ipc
        except ImportError:
            return

        def check(c, e=None):
            try:
                out = next((o.name for o in c.get_outputs() if o.active and o.rect.x == BAR_OUTPUT_X), None)
                ws_name = next((w.name for w in c.get_workspaces() if w.visible and w.output == out), None)
                ws = next((w for w in c.get_tree().workspaces() if w.name == ws_name), None)
                fs = bool(ws and any(n.fullscreen_mode == 1 for n in ws.descendants()))
            except Exception:
                fs = False
            if fs != self.fullscreen:
                self.fullscreen = fs
                GLib.idle_add(lambda: (self.update_visibility(), False)[1])
        while True:
            try:
                c = i3ipc.Connection()
                check(c)
                for ev in (i3ipc.Event.WINDOW_FULLSCREEN_MODE, i3ipc.Event.WINDOW_FOCUS,
                           i3ipc.Event.WINDOW_CLOSE, i3ipc.Event.WORKSPACE_FOCUS):
                    c.on(ev, check)
                c.main()
            except Exception:
                pass
            time.sleep(3)

    # ── ratón ──
    def inside(self, x, y):
        px, py, w, h = self.pill_rect()
        return px <= x <= px + w and py <= y <= py + h

    def on_motion(self, w, e):
        self.set_hover(self.inside(e.x, e.y))
        return True

    def check_pointer(self):
        win = self.get_window()
        if win is None or not self.get_visible():
            self.set_hover(False)
            return False
        _, px, py, _ = win.get_device_position(Gdk.Display.get_default().get_default_seat().get_pointer())
        self.set_hover(self.inside(px, py))
        return False

    def on_press(self, w, e):
        z = next((z for z in reversed(self.zones) if z[0] <= e.x <= z[2] and z[1] <= e.y <= z[3]), None)
        if z and e.button == 1:
            kind, act = z[4]
            if kind == "fn":
                act()
            else:
                run(act)
                if kind == "cmdc":                    # acción que abre algo: cerrar la vista ampliada
                    self.set_open(False)
                else:
                    GLib.timeout_add(400, lambda: (self.poll(), self.redraw(), False)[2])
            return True
        if self.opened:
            if e.button == 3:
                self.set_open(False)
            return True
        if self.notif and self.inside(e.x, e.y):
            self.notif = None
            self.nq.clear()
            self.next_notif()
            if e.button == 1:
                self.app.panels["quick"].open_panel()
            return True
        if self.inside(e.x, e.y):
            if e.button == 1 and self.ind["rec"]:
                run(f"{SCRIPTS}/record.sh")             # clic durante la grabación = detenerla
            elif e.button == 1:
                self.set_open(True)                     # vista ampliada: calendario, música, accesos
            elif e.button == 3:
                self.app.panels["quick"].toggle()       # clic derecho: notificaciones y ajustes rápidos
        return True

    def on_scroll(self, w, e):
        if self.opened and e.x < (self.WMAX - self.cur[0]) / 2 + 320:     # rueda sobre el calendario: meses
            d = -1 if e.direction == Gdk.ScrollDirection.UP else 1 if e.direction == Gdk.ScrollDirection.DOWN else 0
            if d:
                self.cal_move(d)
        return True

    # ── dibujo ──
    def on_draw(self, w, cr):
        wr = self.wave_rect
        if wr and self.mode() == "idle" and not self.anim:
            cx0, cy0, cx1, cy1 = cr.clip_extents()
            if cx0 >= wr[0] - 1 and cy0 >= wr[1] - 1 and cx1 <= wr[2] + 1 and cy1 <= wr[3] + 1:
                # solo la onda: fondo de la píldora en ese trocito + barritas (lo demás no cambió)
                cr.set_operator(cairo.OPERATOR_SOURCE)
                col(cr, C["s1"], 0.82)
                cr.paint()
                cr.set_operator(cairo.OPERATOR_OVER)
                self.wave(cr, wr[0] + 2, (wr[1] + wr[3]) / 2, 16, 1)
                return True
        cr.set_operator(cairo.OPERATOR_SOURCE)
        cr.set_source_rgba(0, 0, 0, 0)
        cr.paint()
        cr.set_operator(cairo.OPERATOR_OVER)
        self.zones = []
        self.wave_rect = None
        x, y, w, h = self.pill_rect()
        r = min(h / 2, 28)
        rrect(cr, x + 0.5, y + 0.5, w - 1, h - 1, r)
        # compacta: igual que la barra (82 %); al crecer se vuelve más opaca para que el texto se lea bien
        col(cr, C["s1"], 0.82 + 0.14 * max(0.0, min(1.0, (h - ISLAND_H) / 60)))
        cr.fill_preserve()
        col(cr, C["s2"], 0.7)
        cr.set_line_width(1)
        cr.stroke()
        tw, th = self.target()
        a = max(0.0, 1 - abs(w - tw) / 40 - abs(h - th) / 20)   # el contenido aparece al llegar al tamaño
        if a <= 0:
            return True
        a = a * a * (3 - 2 * a)                                  # aparición suave
        cr.save()
        rrect(cr, x, y, w, h, r)
        cr.clip()
        getattr(self, "draw_" + self.mode())(cr, x, y, w, h, a)
        cr.restore()
        return True

    # piezas
    def wave(self, cr, x, cy, hmax, a, hexs=None, bars=4):
        """barritas que bailan mientras suena (no es el audio real: no cuesta nada); en pausa, ‖"""
        if not self.playing():
            for i in (0, 1):
                fill_rrect(cr, x + 4 + i * 7, cy - hmax * 0.32, 3, hmax * 0.64, 1.5, C["grey"], a)
            return bars * 5 - 2
        t = time.monotonic()
        for i in range(bars):
            k = 0.30 + 0.70 * (0.5 + 0.5 * math.sin(t * (5.0 + i * 1.7) + i * 1.9)) * \
                (0.6 + 0.4 * math.sin(t * (2.3 + i * 0.9) + i))
            bh = max(3, hmax * k)
            fill_rrect(cr, x + i * 5, cy - bh / 2, 3, bh, 1.5, hexs or C["fg"], a)
        return bars * 5 - 2

    def glyph_center(self, cr, cp, cx, cy, size, hexs, a):
        font(cr, ICON, size)
        e = cr.text_extents(chr(cp))
        col(cr, hexs, a)
        cr.move_to(cx - (e.x_bearing + e.width / 2), cy - (e.y_bearing + e.height / 2))
        cr.show_text(chr(cp))

    def draw_icons(self, cr, items, x, cy, a):
        for k, v in items:
            if k == "rec":
                dot(cr, x + 5, cy, 4, C["red"], a)
                tw = text(cr, v, x + 14, cy + 4, MONO, 10, C["fg"], a, 1)
                x += 16 + tw + 10
            else:
                self.glyph_center(cr, v, x + 9, cy, 13, C["grey"], a)
                x += 22

    def draw_idle(self, cr, x, y, w, h, a):
        cy = y + h / 2
        icons = self.compact_icons()
        cw = self.clock_w()
        if self.music["title"]:
            self.cover(cr, x + 4, cy - 13, 26, 13, a)                      # portada redonda a la izquierda
            text(cr, self.clock_str(), x + w - 16, cy + 4.5, SANS_M, 12, C["fg"], a, 0, "r")   # hora, al final
            fill_rrect(cr, x + w - 16 - cw - 9, cy - 7, 1, 14, 0.5, C["s3"], a)                  # separador
            wx = x + w - 16 - cw - 12 - 18
            self.wave(cr, wx, cy, 16, a)                                    # onda antes de la hora
            if a >= 1 and h == ISLAND_H:
                self.wave_rect = (wx - 2, cy - 9, wx + 20, cy + 9)            # zona que se anima sola
                self.wave_lyr = self.lyr_idx
            iw = self.icons_w(icons)
            self.draw_icons(cr, icons, wx - 10 - iw, cy, a)
            tx = x + 4 + 26 + 12
            room = max(10, wx - 10 - iw - tx - 4)
            if self.lyrics:
                tw = text(cr, self.music["title"], tx, cy + 4, SANS_M, 11.5, C["fg"], a, 0, "l", min(160, room))
                dot(cr, tx + tw + 11, cy, 1.6, C["mute"], a)
                k = self.lyric_idx()
                fade = min(1.0, (time.monotonic() - self.lyr_t) / 0.3)       # la línea nueva aparece suave
                text(cr, self.lyric_at(k) if k >= 0 else "· · ·", tx + tw + 22, cy + 4, SANS, 11.5, C["grey"],
                     a * fade, 0, "l", room - tw - 22)
            else:
                text(cr, self.music["title"], tx, cy + 4, SANS_M, 11.5, C["fg"], a, 0, "l", room)
        else:                                                               # sin música: la hora
            text(cr, self.clock_str(), x + 22, cy + 4.5, SANS_M, 12, C["fg"], a, 0)
            if icons:
                self.draw_icons(cr, icons, x + 22 + cw + 12, cy, a)

    def draw_vol(self, cr, x, y, w, h, a):
        pct, muted = self.vol or (0, False)
        cy = y + h / 2
        self.glyph_center(cr, I_VOL_OFF if muted else I_VOL, x + 26, cy, 16, C["red"] if muted else C["fg"], a)
        bx, bw = x + 48, w - 48 - 58
        fill_rrect(cr, bx, cy - 3, bw, 6, 3, C["s3"], a)
        if not muted and pct:
            fill_rrect(cr, bx, cy - 3, max(6, bw * min(pct, 100) / 100), 6, 3, C["fg"], a)
        text(cr, "MUDO" if muted else f"{pct}%", x + w - 20, cy + 4, MONO, 11, C["fg"], a, 1, "r")

    def draw_track(self, cr, x, y, w, h, a):
        S = h - 20
        self.cover(cr, x + 10, y + 10, S, 12, a)
        tx = x + 10 + S + 14
        tw = w - (tx - x) - 44
        text(cr, self.music["title"], tx, y + h / 2 - 2, SANS_M, 14, C["fg"], a, 0, "l", tw)
        text(cr, self.music["artist"] or "", tx, y + h / 2 + 15, SANS, 11, C["grey"], a, 0, "l", tw)
        self.wave(cr, x + w - 34, y + h / 2, 18, a)

    def fmt(self, secs):
        secs = max(0, int(secs))
        return f"{secs // 60}:{secs % 60:02d}"

    def draw_hover_music(self, cr, x, y, w, h, a):
        S = 64
        self.cover(cr, x + 18, y + 18, S, 14, a)
        tx = x + 18 + S + 16
        tw = w - (tx - x) - 56
        text(cr, self.music["title"], tx, y + 44, SANS_M, 15, C["fg"], a, 0, "l", tw)
        text(cr, self.music["artist"] or "", tx, y + 64, SANS, 11.5, C["grey"], a, 0, "l", tw)
        self.wave(cr, x + w - 40, y + 50, 20, a)
        off = 0
        if self.lyrics:
            off = 78
            k = self.lyric_idx()
            fade = min(1.0, (time.monotonic() - self.lyr_t) / 0.3)
            text(cr, self.lyric_at(k - 1), x + w / 2, y + 112, SANS, 11, C["grey"], a * 0.55, 0, "c", w - 48)
            text(cr, self.lyric_at(k) if k >= 0 else "· · ·", x + w / 2, y + 137, SANS_M, 14.5, C["fg"], a * fade, 0, "c", w - 40)
            text(cr, self.lyric_at(k + 1), x + w / 2, y + 160, SANS, 11, C["grey"], a * 0.55, 0, "c", w - 48)
        # progreso
        py = y + 104 + off
        bx, bw = x + 20, w - 40
        ln = self.length or 0
        pos = self.pos or 0
        if self.playing() and self.pos_t:
            pos += time.monotonic() - self.pos_t                 # avanza entre lecturas
        frac = min(1, pos / ln) if ln else 0
        fill_rrect(cr, bx, py - 2, bw, 4, 2, C["s3"], a)
        if frac:
            fill_rrect(cr, bx, py - 2, max(4, bw * frac), 4, 2, C["fg"], a)
        if ln:
            text(cr, self.fmt(pos), bx, py + 17, MONO, 9, C["grey"], a, 1)
            text(cr, "-" + self.fmt(ln - pos), bx + bw, py + 17, MONO, 9, C["grey"], a, 1, "r")
        # controles: anterior · reproducir (círculo blanco) · siguiente
        cx, cy = x + w / 2, y + 138 + off
        dot(cr, cx, cy, 18, C["fg"], a)
        self.glyph_center(cr, 0xF03E4 if self.playing() else 0xF040A, cx + (0 if self.playing() else 1), cy, 18, C["bg"], a)
        self.glyph_center(cr, 0xF04AE, cx - 62, cy, 20, C["fg"], a)
        self.glyph_center(cr, 0xF04AD, cx + 62, cy, 20, C["fg"], a)
        self.zones.append((cx - 84, cy - 18, cx - 40, cy + 18, ("cmd", f"playerctl -p {_shq(self.pctl())} previous")))
        self.zones.append((cx - 22, cy - 22, cx + 22, cy + 22, ("cmd", f"playerctl -p {_shq(self.pctl())} play-pause")))
        self.zones.append((cx + 40, cy - 18, cx + 84, cy + 18, ("cmd", f"playerctl -p {_shq(self.pctl())} next")))

    def draw_notif(self, cr, x, y, w, h, a):
        n = self.notif or {}
        S = 48
        ix, iy = x + 16, y + (h - S) / 2
        if n.get("pix"):
            self.img(cr, n["pix"], ix, iy, S, S / 2, a)
        else:
            dot(cr, ix + S / 2, iy + S / 2, S / 2, C["s2"], a)
            if n.get("glyph"):
                self.glyph_center(cr, n["glyph"], ix + S / 2, iy + S / 2, 21, C["fg"], a)
            else:
                text(cr, up((n.get("app") or "?")[:1]), ix + S / 2, iy + S / 2 + 6, SANS_M, 18, C["fg"], a, 0, "c")
        crit = (n.get("urgency") or "").upper() == "CRITICAL"
        tx = ix + S + 14
        tw = w - (tx - x) - 22
        more = f"+{len(self.nq)}  ·  " if self.nq else ""
        text(cr, up(n.get("app") or ""), tx, y + 24, MONO, 8, C["red"] if crit else C["grey"], a, 2, "l", tw - 60)
        text(cr, more + "AHORA", x + w - 22, y + 24, MONO, 8, C["grey"], a, 1.5, "r")
        text(cr, n.get("summary") or "", tx, y + 44, SANS_M, 14, C["fg"], a, 0, "l", tw)
        text(cr, n.get("body") or "", tx, y + 62, SANS, 11.5, C["grey"], a, 0, "l", tw)
        # cuenta atrás: línea fina abajo que se va acortando
        if n.get("t0"):
            left = max(0.0, 1 - (time.monotonic() - n["t0"]) / n["dur"])
            lw = (w - 64) * left
            fill_rrect(cr, x + 32, y + h - 5, w - 64, 2, 1, C["s3"], a * 0.8)
            if lw > 2:
                fill_rrect(cr, x + 32 + (w - 64 - lw) / 2, y + h - 5, lw, 2, 1, C["red"] if crit else C["grey"], a)

    MESES = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto",
             "septiembre", "octubre", "noviembre", "diciembre"]
    DIAS = ["lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "domingo"]

    def draw_open(self, cr, x, y, w, h, a):
        import calendar as _cal
        import datetime as _dt
        today = _dt.date.today()
        # ── calendario (izquierda) ──
        m0 = today.month - 1 + self.cal_off
        yr, mo = today.year + m0 // 12, m0 % 12 + 1
        CW, CH = 38, 31
        cx0, cy0 = x + 26, y + 26
        mes = self.MESES[mo - 1].capitalize()
        text(cr, mes, cx0, cy0 + 14, SANS_M, 16, C["fg"], a)
        font(cr, SANS_M, 16)
        mw = width(cr, mes)
        text(cr, str(yr), cx0 + mw + 8, cy0 + 14, SANS, 16, C["grey"], a)
        ax = cx0 + 7 * CW
        for k, (cp, d) in enumerate(((0xF0142, 1), (0xF0141, -1))):        # ‹ ›  (de derecha a izquierda)
            bx = ax - 12 - k * 32
            self.glyph_center(cr, cp, bx, cy0 + 9, 18, C["grey"], a)
            self.zones.append((bx - 15, cy0 - 6, bx + 15, cy0 + 24, ("fn", lambda d=d: self.cal_move(d))))
        if self.cal_off:                                                   # volver a hoy
            hx = ax - 12 - 32 - 26
            text(cr, "HOY", hx, cy0 + 13, MONO, 8.5, C["red"], a, 1.5, "r")
            self.zones.append((hx - 36, cy0 - 4, hx + 4, cy0 + 22, ("fn", lambda: self.cal_move(-self.cal_off))))
        gy = cy0 + 48
        for i, dn in enumerate("LMXJVSD"):
            text(cr, dn, cx0 + i * CW + CW / 2, gy, MONO, 8.5, C["red"] if i >= 5 else C["mute"], a, 0, "c")
        weeks = _cal.Calendar(0).monthdatescalendar(yr, mo)
        for r, wk in enumerate(weeks):
            for i, d in enumerate(wk):
                ccx, ccy = cx0 + i * CW + CW / 2, gy + 12 + r * CH + CH / 2
                if d == today:
                    dot(cr, ccx, ccy, 13, C["red"], a)
                    hexs, alpha = C["fg"], 1
                elif d.month != mo:
                    hexs, alpha = C["mute"], 0.6
                else:
                    hexs, alpha = (C["grey"] if i >= 5 else C["fg"]), 1
                text(cr, str(d.day), ccx, ccy + 4.5, SANS_M if d == today else SANS, 12.5, hexs, a * alpha, 0, "c")
        # separador
        sx = cx0 + 7 * CW + 22
        fill_rrect(cr, sx, y + 26, 1, h - 52, 0.5, C["s3"], a)
        # ── derecha: hora y fecha ──
        rx = sx + 24
        rw = x + w - rx - 26
        t = clock_text()
        tw_ = text(cr, t, rx - 2, y + 68, DOTS, 46, C["fg"], a, 1)
        if ampm():
            text(cr, ampm(), rx + tw_ + 8, y + 68, MONO, 11, C["grey"], a, 1)
        fecha = f"{self.DIAS[today.weekday()]} {today.day} de {self.MESES[today.month - 1]}"
        text(cr, fecha, rx, y + 94, SANS, 13, C["grey"], a, 0, "l", rw)
        # ── música (o el tiempo si no suena nada) ──
        my = y + 116
        fill_rrect(cr, rx - 2, my, rw + 4, 82, 16, C["s2"], a * 0.8)
        if self.music["title"]:
            self.cover(cr, rx + 10, my + 11, 60, 12, a)
            tx, tw = rx + 82, rw - 82 - 6
            text(cr, self.music["title"], tx, my + 27, SANS_M, 13, C["fg"], a, 0, "l", tw)
            text(cr, self.music["artist"] or "", tx, my + 44, SANS, 11, C["grey"], a, 0, "l", tw)
            by = my + 64
            pc = _shq(self.pctl())
            for k, (cp, cmd) in enumerate(((0xF04AE, "previous"),
                                           (0xF03E4 if self.playing() else 0xF040A, "play-pause"),
                                           (0xF04AD, "next"))):
                bx = tx + 10 + k * 40
                if cmd == "play-pause":
                    dot(cr, bx, by, 12, C["fg"], a)
                    self.glyph_center(cr, cp, bx + (0 if self.playing() else 1), by, 13, C["bg"], a)
                else:
                    self.glyph_center(cr, cp, bx, by, 15, C["fg"], a)
                self.zones.append((bx - 16, by - 14, bx + 16, by + 14, ("cmd", f"playerctl -p {pc} {cmd}")))
            self.wave(cr, rx + rw - 26, by, 14, a)
        else:
            wp = getattr(self.app, "weather", None)
            cur = getattr(wp, "cur", None) or {}
            day = getattr(wp, "today", None) or {}
            if cur:
                self.glyph_center(cr, weather_icon(cur.get("weatherCode")), rx + 38, my + 41, 26, C["fg"], a)
                tw2 = text(cr, f"{cur.get('temp_C', '–')}°", rx + 70, my + 50, DOTS, 30, C["fg"], a, 1)
                desc = ((cur.get("lang_es") or [{}])[0].get("value") or "").lower()
                text(cr, desc, rx + 70 + tw2 + 14, my + 38, SANS_M, 12.5, C["fg"], a, 0, "l", rw - tw2 - 96)
                text(cr, f"{day.get('mintempC', '–')}° / {day.get('maxtempC', '–')}°", rx + 70 + tw2 + 14, my + 56,
                     SANS, 11, C["grey"], a, 0, "l", rw - tw2 - 96)
            else:
                text(cr, "sin música", rx + rw / 2, my + 46, SANS, 12, C["mute"], a, 0, "c")
        # ── accesos rápidos ──
        tgl = [
            (I_BELL_OFF, self.ind["dnd"], ("cmd", "dunstctl set-paused toggle")),
            (I_COFFEE, self.ind["caf"], ("cmd", f"glyph-python {gp.CFG}/apply.py caffeine")),
            (I_PHONE, self.ind["relay"], ("cmd", f"{SCRIPTS}/audiorelay-toggle.sh")),
            (0xF044A, bool(self.ind["rec"]), ("cmdc", f"{SCRIPTS}/record.sh full")),
            (0xF0104, False, ("cmdc", "flameshot gui")),
            (0xF0493, False, ("fn", lambda: (self.set_open(False), self.app.panels["quick"].toggle()))),
        ]
        n = len(tgl)
        gap = (rw - n * 36) / (n - 1)
        ty = y + h - 26 - 18
        for k, (cp, on, act) in enumerate(tgl):
            bx = rx + 18 + k * (36 + gap)
            dot(cr, bx, ty, 18, C["fg"] if on else C["s2"], a)
            if not on:
                cr.arc(bx, ty, 17.5, 0, 2 * math.pi)
                col(cr, C["s3"], a)
                cr.set_line_width(1)
                cr.stroke()
            self.glyph_center(cr, cp, bx, ty, 15, C["bg"] if on else C["fg"], a)
            self.zones.append((bx - 18, ty - 18, bx + 18, ty + 18, act))

    def draw_hover(self, cr, x, y, w, h, a):
        cy = y + h / 2
        t = clock_text() + (" " + ampm() if ampm() else "")
        text(cr, t, x + 22, cy + 7, DOTS, 19, C["fg"], a, 1)
        text(cr, up(time.strftime("%a %d").replace(".", "")), x + w - 22, cy + 4, MONO, 10, C["grey"], a, 2, "r")


# ── inactividad (para suspender) ────────────────────────────────────────────
class XIdle:
    """segundos sin teclado ni ratón, vía la extensión XScreenSaver de X11"""

    def __init__(self):
        import ctypes as ct
        self.ct = ct

        class Info(ct.Structure):
            _fields_ = [("window", ct.c_ulong), ("state", ct.c_int), ("kind", ct.c_int),
                        ("til_or_since", ct.c_ulong), ("idle", ct.c_ulong), ("eventMask", ct.c_ulong)]
        self.x11 = ct.CDLL("libX11.so.6")
        self.xss = ct.CDLL("libXss.so.1")
        self.x11.XOpenDisplay.restype = ct.c_void_p
        self.x11.XOpenDisplay.argtypes = [ct.c_char_p]
        self.x11.XDefaultRootWindow.restype = ct.c_ulong
        self.x11.XDefaultRootWindow.argtypes = [ct.c_void_p]
        self.xss.XScreenSaverAllocInfo.restype = ct.POINTER(Info)
        self.xss.XScreenSaverQueryInfo.argtypes = [ct.c_void_p, ct.c_ulong, ct.POINTER(Info)]
        self.dpy = self.x11.XOpenDisplay(None)
        self.root = self.x11.XDefaultRootWindow(self.dpy)
        self.info = self.xss.XScreenSaverAllocInfo()

    def seconds(self):
        self.xss.XScreenSaverQueryInfo(self.dpy, self.root, self.info)
        return self.info.contents.idle / 1000


# ── aplicación ───────────────────────────────────────────────────────────────
class App(Gtk.Application):
    def __init__(self):
        super().__init__(application_id="mx.glyph.panels", flags=Gio.ApplicationFlags.HANDLES_COMMAND_LINE)
        self.panels = {}
        self.edge = {"since": None, "which": None}

    def do_startup(self):
        Gtk.Application.do_startup(self)
        self.hold()
        # que "kill" (SIGTERM/SIGINT) cierre el proceso: el bucle de GTK no deja actuar a Python
        import signal
        for sig in (signal.SIGTERM, signal.SIGINT):
            GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, sig, lambda *a: (self.quit(), False)[1])
        self.data = Data()
        self.panels = {"quick": Quick(self, self.data), "launcher": Launcher(self, self.data),
                       "prefs": Prefs(self, self.data), "keys": Keys(self, self.data),
                       "spaces": Spaces(self, self.data)}
        self.island = Island(self)
        self.weather = WeatherPill(self)
        self.sysinfo = SysPill(self)
        self.wspill = WsPill(self)
        self.status = StatusPill(self)
        self.dock = Dock(self)
        self.tabs = TabBars(self)
        st = load_state()
        if st["night"] or st["brightness"] < 1:
            apply_display(st)                      # restaurar brillo / luz nocturna al iniciar sesión
        GLib.timeout_add(150, self.watch_edges)
        try:
            self.idle = XIdle()
            self.last_suspend = 0
            GLib.timeout_add_seconds(20, self.watch_idle)
        except OSError as e:
            print("glyph-panels: sin XScreenSaver, no habrá suspensión por inactividad:", e, file=sys.stderr)

    def watch_idle(self):
        """suspender tras N minutos sin uso (Prefs → REPOSO), salvo cafeína, modo juego o música sonando"""
        mins = int(prefs()["idle"]["suspend"])
        if mins <= 0 or os.path.exists(gp.CAFFEINE) or os.path.exists(f"/tmp/glyph-game-{USER}"):
            return True
        idle = self.idle.seconds()
        if idle >= mins * 60 and time.monotonic() - self.last_suspend > mins * 60:
            if "Playing" in sh("playerctl -a status"):
                return True
            self.last_suspend = time.monotonic()
            self.close_all()
            run("systemctl suspend")
        return True

    def do_command_line(self, cl):
        args = cl.get_arguments()[1:]
        cmd = args[0] if args else "daemon"
        if cmd in self.panels:
            self.panels[cmd].toggle()
        elif cmd == "close":
            self.close_all()
        elif cmd in ("lock", "unlock"):
            self.set_locked(cmd == "lock")
        return 0

    def set_locked(self, v):
        """pantalla de bloqueo: las ventanas Glyph flotan por encima de todo (también de i3lock), así que
        se esconden para no mostrar notificaciones, música ni nada con la PC bloqueada"""
        self.locked = v
        self.close_all()
        self.island.update_visibility()
        self.dock.update_visibility()
        self.dock.place_weather()
        self.tabs.last = None
        if v:
            self.tabs.apply([])
        else:
            run("i3-msg -t send_tick glyph-unlock")      # las pestañas se vuelven a calcular

    def close_all(self, except_=None):
        for p in self.panels.values():
            if p is not except_:
                p.close_panel()

    def watch_edges(self):
        """borde derecho de la pantalla → Quick (con pausa de 350 ms)"""
        if (not prefs()["shell"]["edges"] or os.path.exists(f"/tmp/glyph-game-{USER}")
                or any(p.get_visible() for p in self.panels.values())):
            self.edge["since"] = None
            return True
        disp = Gdk.Display.get_default()
        _, x, y = disp.get_default_seat().get_pointer().get_position()[0:3]
        g = disp.get_monitor_at_point(x, y).get_geometry()
        right = max(m.get_geometry().x + m.get_geometry().width
                    for m in (disp.get_monitor(i) for i in range(disp.get_n_monitors())))
        # borde derecho → Quick (el Deck se quitó: el clima y el sistema viven ahora junto al dock)
        which = "quick" if x >= right - 1 else None
        if which != self.edge["which"]:
            self.edge = {"since": time.monotonic(), "which": which}
        elif which and self.edge["since"] and time.monotonic() - self.edge["since"] > 0.35:
            self.edge["since"] = None
            self.panels[which].open_panel()
        return True


if __name__ == "__main__":
    sys.exit(App().run(sys.argv))
