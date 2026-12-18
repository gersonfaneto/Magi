#!/usr/bin/env python3
"""GLYPH · fondo animado (solo el monitor principal).

    live-wall.py VIDEO.h264     reproduce en bucle detrás de todas las ventanas
    live-wall.py stop           lo quita

Pensado para gastar lo mínimo con la GT 710:
  · la tarjeta decodifica el vídeo (nvh264dec, NVDEC); el procesador casi no trabaja
  · vídeo preparado por wallpaper.sh: 1080p, 30 fps, H.264 puro (sin contenedor)
  · se mueve también detrás de las ventanas (translúcidas); se PAUSA solo cuando no se ve:
    pantalla completa en el monitor principal, modo juego o pantalla bloqueada (en pausa gasta ~0)
  · ventana sin entrada de ratón (los clics pasan al escritorio), siempre por debajo de todo
"""
import os
import signal
import sys
import threading

# el driver NVIDIA espera los cuadros dando vueltas (busy-wait) y gasta CPU: que duerma en su lugar
os.environ.setdefault("__GL_YIELD", "USLEEP")
# sin vsync propio: picom ya sincroniza la pantalla entera (no hay cortes) y así el hilo de GL no se queda esperando
os.environ.setdefault("__GL_SYNC_TO_VBLANK", "0")

import gi  # noqa: E402

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("GdkX11", "3.0")
gi.require_version("Gst", "1.0")
gi.require_version("GstVideo", "1.0")
from gi.repository import Gdk, GdkX11, GLib, Gst, GstVideo, Gtk  # noqa: E402,F401

USER = os.environ.get("USER", "")
PIDF = f"/tmp/glyph-livewall-{USER}.pid"
GAME = f"/tmp/glyph-game-{USER}"
LOCK = f"/tmp/glyph-locked-{USER}"
BAR_OUTPUT_X = 0            # el monitor principal empieza en x=0 (como en panels.py)
CHUNK = 64 * 1024


def stop_running():
    try:
        pid = int(open(PIDF).read())
        if pid != os.getpid():
            os.kill(pid, signal.SIGTERM)
    except (OSError, ValueError):
        pass


class LiveWall(Gtk.Window):
    def __init__(self, path):
        super().__init__(type=Gtk.WindowType.POPUP)       # sin gestor de ventanas: i3 no la toca
        with __import__("warnings").catch_warnings():
            __import__("warnings").simplefilter("ignore")
            self.set_wmclass("glyph-livewall", "glyph-livewall")
        self.set_title("glyph-livewall")
        self.set_app_paintable(True)
        self.connect("draw", self.on_draw)
        g = Gdk.Display.get_default().get_monitor_at_point(BAR_OUTPUT_X + 1, 1).get_geometry()
        self.geo = g
        self.move(g.x, g.y)
        self.set_size_request(g.width, g.height)
        self.realize()
        self.get_window().input_shape_combine_region(__import__("cairo").Region(), 0, 0)  # clics → escritorio
        self.xid = self.get_window().get_xid()
        self.show_all()
        self.get_window().lower()

        self.data = open(path, "rb").read()
        self.off = 0
        self.playing = None
        self.covered = False
        self.build_pipeline()
        self.update()
        GLib.timeout_add_seconds(2, self.tick)
        threading.Thread(target=self.watch_i3, daemon=True).start()

    def on_draw(self, w, cr):
        cr.set_source_rgb(0, 0, 0)
        cr.paint()
        return False

    # ── vídeo ──
    def build_pipeline(self):
        dec = os.environ.get("LIVEWALL_DEC") or (
            "nvh264dec" if Gst.ElementFactory.find("nvh264dec")
            else "vaapih264dec" if Gst.ElementFactory.find("vaapih264dec")
            else "avdec_h264 ! videoconvert")
        self.pipe = Gst.parse_launch(
            "appsrc name=src is-live=false format=bytes block=false "
            "caps=video/x-h264,stream-format=byte-stream,framerate=30/1 ! "
            f"h264parse ! video/x-h264,framerate=30/1 ! {dec} ! "
            + os.environ.get("LIVEWALL_SINK", "glimagesink name=sink force-aspect-ratio=false handle-events=false"))
        self.src = self.pipe.get_by_name("src")
        self.src.connect("need-data", self.need_data)
        bus = self.pipe.get_bus()
        bus.enable_sync_message_emission()
        bus.connect("sync-message::element", self.on_sync)
        bus.add_signal_watch()
        bus.connect("message::error", self.on_error)

    def need_data(self, src, length):
        """el archivo se repite sin fin: al acabar vuelve al principio (bucle sin saltos)"""
        if self.off >= len(self.data):
            self.off = 0
        chunk = self.data[self.off:self.off + CHUNK]
        self.off += len(chunk)
        src.emit("push-buffer", Gst.Buffer.new_wrapped(chunk))

    def on_sync(self, bus, msg):
        if GstVideo.is_video_overlay_prepare_window_handle_message(msg):
            msg.src.set_window_handle(self.xid)

    def on_error(self, bus, msg):
        err, dbg = msg.parse_error()
        print("live-wall:", err.message, dbg, file=sys.stderr)
        Gtk.main_quit()

    # ── ¿se ve? ──
    def visible(self):
        return not (self.covered or os.path.exists(GAME) or os.path.exists(LOCK))

    def update(self):
        want = self.visible()
        if want != self.playing:
            self.playing = want
            self.pipe.set_state(Gst.State.PLAYING if want else Gst.State.PAUSED)
        return False

    def tick(self):
        self.get_window().lower()          # por si algo la subió
        self.update()
        return True

    def watch_i3(self):
        try:
            import i3ipc
        except ImportError:
            return

        def check(c, e=None):
            try:
                out = next(o.name for o in c.get_outputs() if o.active and o.rect.x == BAR_OUTPUT_X)
                name = next(w.name for w in c.get_workspaces() if w.visible and w.output == out)
                ws = next(w for w in c.get_tree().workspaces() if w.name == name)
                # se mueve también detrás de las ventanas (son translúcidas): solo la tapa la pantalla completa
                cov = any(n.fullscreen_mode == 1 for n in ws.descendants())
            except Exception:
                cov = False
            if cov != self.covered:
                self.covered = cov
                GLib.idle_add(self.update)
        while True:
            try:
                c = i3ipc.Connection()
                check(c)
                for ev in (i3ipc.Event.WORKSPACE_FOCUS, i3ipc.Event.WINDOW_NEW, i3ipc.Event.WINDOW_CLOSE,
                           i3ipc.Event.WINDOW_MOVE, i3ipc.Event.WINDOW_FLOATING,
                           i3ipc.Event.WINDOW_FULLSCREEN_MODE, i3ipc.Event.OUTPUT):
                    c.on(ev, check)
                c.main()
            except Exception:
                pass
            __import__("time").sleep(3)


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return
    stop_running()
    if sys.argv[1] == "stop":
        return
    with open(PIDF, "w") as f:
        f.write(str(os.getpid()))
    Gst.init(None)
    LiveWall(sys.argv[1])
    signal.signal(signal.SIGTERM, lambda *a: GLib.idle_add(Gtk.main_quit))
    try:
        Gtk.main()
    finally:
        try:
            if int(open(PIDF).read()) == os.getpid():
                os.remove(PIDF)
        except (OSError, ValueError):
            pass


if __name__ == "__main__":
    main()
