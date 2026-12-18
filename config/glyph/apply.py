#!/usr/bin/env python3
"""GLYPH · preferencias: guardar y aplicar.

  apply.py all        aplica todo (lo llama session-start.sh al iniciar sesión)
  apply.py caffeine   alterna la cafeína (no bloquear ni apagar la pantalla)
  apply.py <sección>  aplica una sección: idle, input, windows, look, display

Las preferencias viven en ~/.config/glyph/prefs.json (las edita Prefs, Super+I).
Para conky (Lua) se escribe además ~/.config/glyph/prefs.lua con lo que necesitan la barra y el Home.
Brillo y luz nocturna siguen en ~/.cache/glyph/display.json (los comparte Quick).
"""
import copy
import json
import os
import subprocess
import sys

HOME = os.path.expanduser("~")
CFG = f"{HOME}/.config/glyph"
PREFS = f"{CFG}/prefs.json"
PREFS_LUA = f"{CFG}/prefs.lua"
DISPLAY = f"{HOME}/.cache/glyph/display.json"
I3_PREFS = f"{HOME}/.config/i3/prefs.conf"
PICOM_ANIM = f"{HOME}/.config/picom/animations.conf"
USER = os.environ.get("USER", "")
CAFFEINE = f"/tmp/glyph-caffeine-{USER}"

DEFAULTS = {
    # widgets del Home en orden (cuadrícula de 3 columnas): como la laptop por defecto
    "home": {"show": False, "widgets": ["system", "cat", "player", "cava", "volume", "ram"]},
    "deck": {"clock": True, "weather": True, "system": True, "net": True, "media": True},
    "look": {"animations": True},
    "windows": {"inner": 10, "outer": 6, "border": 2, "autotiling": True},
    "input": {"layout": "br", "mouse_speed": 0.0, "natural": False, "repeat_delay": 300, "repeat_rate": 30},
    "idle": {"lock": 10, "off": 15, "suspend": 0},          # minutos; 0 = nunca
    "shell": {"bar_24h": False, "clock_24h": True, "edges": True, "super_tap": True},
}

GLOBAL_ANIMATIONS = """# GLYPH · animaciones generales de ventanas (Prefs → LOOK las activa/desactiva; este archivo se regenera)
animations = (
    { triggers = [ "open", "show" ];   preset = "appear";    scale = 0.93; duration = 0.20; },
    { triggers = [ "close", "hide" ];  preset = "disappear"; scale = 0.95; duration = 0.14; },
    { triggers = [ "geometry" ];       preset = "geometry-change"; duration = 0.20; }
);
"""


# ── guardar / cargar ─────────────────────────────────────────────────────────
def merge(base, over):
    out = copy.deepcopy(base)
    for k, v in (over or {}).items():
        if isinstance(v, dict) and isinstance(out.get(k), dict):
            out[k] = merge(out[k], v)
        elif k in out:
            out[k] = v
    return out


def load():
    try:
        with open(PREFS) as f:
            return merge(DEFAULTS, json.load(f))
    except (OSError, ValueError):
        return copy.deepcopy(DEFAULTS)


def lua_value(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return repr(v)
    if isinstance(v, dict):
        return "{ " + ", ".join(f"{k} = {lua_value(x)}" for k, x in v.items()) + " }"
    if isinstance(v, (list, tuple)):
        return "{ " + ", ".join(lua_value(x) for x in v) + " }"
    return json.dumps(str(v))


def save(p):
    os.makedirs(CFG, exist_ok=True)
    tmp = PREFS + ".tmp"
    with open(tmp, "w") as f:
        json.dump(p, f, indent=2)
    os.replace(tmp, PREFS)
    tmp = PREFS_LUA + ".tmp"
    with open(tmp, "w") as f:
        f.write("-- generado por ~/.config/glyph/apply.py (no editar: usa Prefs, Super+I)\n")
        f.write("return " + lua_value({"home": p["home"], "shell": p["shell"]}) + "\n")
    os.replace(tmp, PREFS_LUA)


def load_display():
    try:
        with open(DISPLAY) as f:
            d = json.load(f)
    except (OSError, ValueError):
        d = {}
    return {"brightness": float(d.get("brightness", 1.0)), "night": bool(d.get("night", False)),
            "temp": int(d.get("temp", 4000))}


def save_display(d):
    os.makedirs(os.path.dirname(DISPLAY), exist_ok=True)
    with open(DISPLAY, "w") as f:
        json.dump(d, f)


# ── utilidades ───────────────────────────────────────────────────────────────
def sh(cmd):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True, stdin=subprocess.DEVNULL).stdout


def bg(cmd):
    subprocess.Popen(cmd, shell=True, start_new_session=True, stdin=subprocess.DEVNULL,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def pointers():
    """ids de ratones/touchpads con libinput"""
    ids = []
    for i in sh("xinput list --id-only").split():
        props = sh(f"xinput list-props {i}")
        if "libinput Accel Speed (" in props and "XTEST" not in sh(f"xinput list --name-only {i}"):
            ids.append(i)
    return ids


# ── aplicar ──────────────────────────────────────────────────────────────────
def apply_idle(p):
    """bloqueo = salvapantallas de X (xss-lock bloquea al activarse) · apagado = DPMS.
    La suspensión la vigila el proceso de los paneles (panels.py) con el tiempo de inactividad."""
    i = p["idle"]
    if os.path.exists(CAFFEINE):
        sh("xset s off -dpms")
        return
    lock = int(i["lock"]) * 60
    off = int(i["off"]) * 60
    sh(f"xset s {lock} {lock}" if lock else "xset s off")
    sh(f"xset +dpms dpms 0 0 {off}" if off else "xset -dpms")


def toggle_caffeine():
    if os.path.exists(CAFFEINE):
        os.remove(CAFFEINE)
    else:
        open(CAFFEINE, "w").close()
    apply_idle(load())


def apply_input(p):
    i = p["input"]
    layout = i.get("layout") or "br"
    variant = "thinkpad" if layout == "br" else ""
    sh(f"setxkbmap -layout {layout}" + (f" -variant {variant}" if variant else "") + " -option -option grp:alt_shift_toggle")
    sh(f"xset r rate {int(i['repeat_delay'])} {int(i['repeat_rate'])}")
    for d in pointers():
        sh(f"xinput set-prop {d} 'libinput Accel Speed' {float(i['mouse_speed']):.2f}")
        sh(f"xinput set-prop {d} 'libinput Natural Scrolling Enabled' {1 if i['natural'] else 0}")
    # xcape debe (re)arrancar después de setxkbmap, que reinicia el mapa de teclas
    sh("pkill -x xcape")
    if p["shell"]["super_tap"]:
        bg('sleep 0.4; xcape -t 250 -e "Super_L=Super_L|F12"')


def apply_windows(p, live=True):
    w = p["windows"]
    with open(I3_PREFS, "w") as f:
        f.write("# generado por Prefs (Super+I) · ~/.config/glyph/apply.py — no editar a mano\n")
        f.write(f"gaps inner {int(w['inner'])}\ngaps outer {int(w['outer'])}\n")
        f.write(f"default_border pixel {int(w['border'])}\ndefault_floating_border pixel {int(w['border'])}\n")
    if live:
        sh(f"i3-msg -q 'gaps inner all set {int(w['inner'])}; gaps outer all set {int(w['outer'])}'")
        sh(f"i3-msg -q '[class=\".*\"] border pixel {int(w['border'])}'")
        # la bandeja de iconos vive dentro de la barra: nunca lleva borde
        sh("i3-msg -q '[class=\"stalonetray\"] border pixel 0'")
        sh("i3-msg -t send_tick glyph-gaps")     # bar-gaps.py rehace el hueco de la barra
    running = sh("pgrep -x autotiling").strip() or sh("pgrep -f '[a]utotiling'").strip()
    if w["autotiling"] and not running:
        bg("autotiling")
    elif not w["autotiling"] and running:
        sh("pkill -f '[a]utotiling'")


def apply_look(p, live=True):
    text = (GLOBAL_ANIMATIONS if p["look"]["animations"] else
            "# GLYPH · animaciones de ventanas desactivadas desde Prefs\n")
    try:
        with open(PICOM_ANIM) as f:
            same = f.read() == text
    except OSError:
        same = False
    if not same:
        # escritura atómica: al iniciar sesión picom arranca a la vez y podía leer el archivo a medias
        tmp = PICOM_ANIM + ".tmp"
        with open(tmp, "w") as f:
            f.write(text)
        os.replace(tmp, PICOM_ANIM)
    if live and not same:
        sh("pkill -USR1 -x picom")              # picom recarga la config


def apply_display(d):
    temp = int(d.get("temp", 4000)) if d["night"] else 6500
    bg(f"gammastep -m randr -P -O {temp} -b {max(0.3, d['brightness']):.2f}")


def apply_all():
    p = load()
    save(p)                                     # asegura prefs.lua actualizado
    apply_idle(p)
    apply_input(p)
    apply_windows(p, live=True)
    apply_look(p, live=False)
    d = load_display()
    if d["night"] or d["brightness"] < 1:
        apply_display(d)


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "all"
    p = load()
    {"all": apply_all,
     "caffeine": toggle_caffeine,
     "idle": lambda: apply_idle(p),
     "input": lambda: apply_input(p),
     "windows": lambda: apply_windows(p),
     "look": lambda: apply_look(p),
     "display": lambda: apply_display(load_display())}.get(cmd, apply_all)()
