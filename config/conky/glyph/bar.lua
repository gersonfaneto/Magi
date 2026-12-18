-- GLYPH · barra vertical: logo (lanzador) · workspaces en puntos · reloj apilado · estado.
-- Clic izquierdo = acción principal, derecho = secundaria, rueda = workspaces (o volumen sobre el altavoz).
require 'cairo'
pcall(require, 'cairo_xlib')
dofile(os.getenv('HOME') .. '/.config/conky/glyph/common.lua')

local S = HOME .. '/.config/i3/scripts/'
local ICON = 'JetBrainsMono Nerd Font'
local X, W_PILL, CX = 14, 64, 46       -- píldora: x, ancho, centro
local OUTPUT = 'eDP-1'                 -- monitor donde vive la barra
local BASE_WS = 10                      -- workspaces 1..10 siempre visibles
local I = function(cp) return utf8.char(cp) end

-- ── datos ────────────────────────────────────────────────────────────────────
local cache, stamp = {}, {}
local function every(key, secs, fn)
    local t = os.time()
    if not stamp[key] or t - stamp[key] >= secs then
        stamp[key] = t
        local ok, v = pcall(fn)
        if ok then cache[key] = v end
    end
    return cache[key]
end
local function refresh(key) stamp[key] = nil end

local function sh(cmd)
    local p = io.popen('exec </dev/null; timeout 2 ' .. cmd .. ' 2>/dev/null')
    if not p then return '' end
    local out = p:read('*a') or ''
    p:close()
    return (out:gsub('%s+$', ''))
end

local function run(cmd) os.execute('(' .. cmd .. ') >/dev/null 2>&1 &') end

local function readfile(p)
    local f = io.open(p)
    if not f then return nil end
    local s = f:read('*l'); f:close()
    return s
end

-- workspaces: se piden en cada cuadro (i3-msg es muy rápido) para que el cambio se vea al instante
-- workspaces: los escribe ~/.config/i3/scripts/bar-gaps.py en /tmp/glyph-ws-$USER cada vez que i3
-- cambia algo; leer un archivo por cuadro es barato (permite animar a 20 fps). Si falta, se pregunta a i3.
local WS_FILE = '/tmp/glyph-ws-' .. (os.getenv('USER') or '')
local function ws_lines()
    local f = io.open(WS_FILE)
    if f then
        local s = f:read('*a'); f:close()
        if s and s ~= '' then return s end
    end
    return every('ws_fallback', 1, function()
        return sh("i3-msg -t get_workspaces | jq -r '.[] | \"\\(.num) \\(.focused) \\(.visible) \\(.urgent) \\(.output)\"'")
    end) or ''
end

local function workspaces()
    local list, seen = {}, {}
    for line in ws_lines():gmatch('[^\n]+') do
        local n, f, v, u, o = line:match('^(%-?%d+) (%a+) (%a+) (%a+) (.+)$')
        n = tonumber(n)
        if n and (o == OUTPUT or n <= BASE_WS) then
            seen[n] = { num = n, focused = f == 'true', visible = v == 'true' and o == OUTPUT,
                        urgent = u == 'true', exists = true, here = o == OUTPUT }
        end
    end
    for n = 1, BASE_WS do list[#list + 1] = seen[n] or { num = n, exists = false } end
    for n, w in pairs(seen) do if n > BASE_WS and w.here then list[#list + 1] = w end end
    table.sort(list, function(a, b) return a.num < b.num end)
    return list
end

local function net()
    return every('net', 3, function()
        local wifi, up = false, false
        for _, i in ipairs({ 'wlan0', 'wlp1s0', 'wlp2s0', 'wlp3s0' }) do
            if readfile('/sys/class/net/' .. i .. '/operstate') then wifi = true end
        end
        for i in sh('ls /sys/class/net'):gmatch('%S+') do
            if i ~= 'lo' and readfile('/sys/class/net/' .. i .. '/operstate') == 'up' then
                up = true
                if i:match('^wl') then wifi = true end
            end
        end
        return { wifi = wifi, up = up }
    end) or { up = false }
end

local function bt()
    return every('bt', 5, function()
        -- sin adaptador, bluetoothctl se queda esperando: entonces ni se pregunta y el icono se oculta
        if not sh('ls /sys/class/bluetooth'):match('hci') then return { none = true } end
        local on = sh('bluetoothctl show'):match('Powered: yes') ~= nil
        local conn = on and sh('bluetoothctl devices Connected') ~= ''
        return { on = on, conn = conn }
    end) or { on = false }
end

local function vol()
    return every('vol', 1, function()
        local m = sh('pactl get-sink-mute @DEFAULT_SINK@'):match('yes') ~= nil
        local v = tonumber(sh('pactl get-sink-volume @DEFAULT_SINK@'):match('(%d+)%%')) or 0
        return { mute = m, v = v }
    end) or { mute = false, v = 0 }
end

local function notif()
    return every('notif', 3, function()
        return { dnd = sh('dunstctl is-paused') == 'true', n = tonumber(sh('dunstctl count history')) or 0 }
    end) or { dnd = false, n = 0 }
end

local function profile()
    return every('prof', 5, function() return sh('powerprofilesctl get') end) or ''
end

local function layout()
    return every('kb', 1, function()
        local names = {}
        for l in (sh('setxkbmap -query'):match('layout:%s*(%S+)') or 'us'):gmatch('[^,]+') do names[#names + 1] = l end
        local mask = tonumber(sh('xset -q'):match('LED mask:%s*(%x+)') or '0', 16) or 0
        local g = (mask & 0x1000) ~= 0 and 2 or 1   -- el bit 13 indica el segundo grupo de teclado
        return (names[g] or names[1] or 'us'):upper()
    end) or ''
end

-- ── zonas clicables (se rellenan al dibujar) ─────────────────────────────────
local zones, hover_y = {}, nil
local function zone(y1, y2, actions) zones[#zones + 1] = { y1 = y1, y2 = y2, a = actions } end
local function hovered(y1, y2) return hover_y and hover_y >= y1 and hover_y <= y2 end

local function icon(cr, cp, y, hex, size)
    text(cr, I(cp), CX, y, ICON, size or 17, hex, 1, 0, 'c')
end

-- logo Glyph: anillo de puntos con un punto central (rojo al pasar el ratón)
local function draw_logo(cr, y)
    local h = hovered(y - 26, y + 26)
    for i = 0, 15 do
        local a = i * 2 * math.pi / 16
        dot(cr, CX + 15 * math.cos(a), y + 15 * math.sin(a), 1.6, C.fg, h and 1 or 0.85)
    end
    dot(cr, CX, y, 4, h and C.red or C.fg, 1)
    zone(y - 26, y + 26, { left = 'glyph-python ~/.config/glyph/panels.py launcher', right = 'glyph-python ~/.config/glyph/panels.py prefs' })
end

-- indicador del escritorio visible: una píldora que se desliza (interpolación suave) entre los puntos
-- indicador del escritorio visible: una píldora que viaja entre los puntos en 0,18 s con frenado suave
-- (animación por tiempo real, no por cuadros: igual de rápida aunque conky vaya a pocos fps)
local DUR = 0.18
local pill = { y = nil, from = nil, to = nil, t0 = 0, a = 1, moving = false }

-- ritmo de la barra: 25 fps solo mientras se mueve el indicador o el ratón está encima;
-- en reposo ~7 fps (cada cuadro obliga a picom a recomponer, y la GT 710 va justa)
local FAST, IDLE, cur_interval = 0.04, 0.15, nil
local function set_interval(v)
    if v ~= cur_interval and conky_set_update_interval then conky_set_update_interval(v); cur_interval = v end
end
local hover_r = {}          -- radio de cada punto al pasar el ratón
local function approach(cur, target, k) return cur + (target - cur) * k end
local function now()
    local f = io.open('/proc/uptime'); if not f then return os.time() end
    local t = f:read('*n'); f:close(); return t
end
local function ease_out(x) return 1 - (1 - x) ^ 3 end

local WS_STEP = 24
local function draw_workspaces(cr, y0)
    local step = WS_STEP
    local target, focused
    for i, w in ipairs(workspaces()) do
        local y = y0 + (i - 1) * step
        zone(y - 12, y + 12, { left = 'i3-msg -q workspace number ' .. w.num })
        if w.visible then target, focused = y, w.focused end
        local h = hovered(y - 12, y + 12)
        hover_r[w.num] = approach(hover_r[w.num] or 3.4, h and 4.6 or 3.4, 0.6)
        local hex = w.urgent and C.red or (w.exists and C.fg or C.mute)
        dot(cr, CX, y, hover_r[w.num], hex, w.exists and 0.8 or 0.9)
    end
    if not target then return end
    local t = now()
    if not pill.y then pill.y, pill.from, pill.to = target, target, target end
    if target ~= pill.to then                      -- nuevo destino: arranca desde donde esté ahora
        pill.from, pill.to, pill.t0 = pill.y, target, t
    end
    local p = math.min(1, (t - pill.t0) / DUR)
    pill.moving = p < 1
    pill.y = pill.from + (pill.to - pill.from) * ease_out(p)
    -- se estira a mitad de camino (como el indicador de Glyph) y llega con su tamaño normal
    local hgt = 26 + math.min(math.abs(pill.to - pill.from), 3 * step) * 0.35 * math.sin(math.pi * p)
    pill.a = focused and 1 or 0.55
    rrect(cr, CX - 3.5, pill.y - hgt / 2, 7, hgt, 3.5)
    col(cr, C.fg, pill.a); cairo_fill(cr)
end

local function draw_clock(cr, y)
    -- formato de 12 horas: hora sin cero inicial, minutos, AM/PM y el día
    local h = hovered(y - 36, y + 76)
    local hh, mm, ampm = clock_parts(prefs().shell.bar_24h)     -- 12/24 h según Prefs → SHELL
    text(cr, hh, CX, y, DOTS, 25, C.fg, 1, 1, 'c')
    text(cr, mm, CX, y + 28, DOTS, 25, C.fg, 1, 1, 'c')
    local dy = 50
    if ampm ~= '' then text(cr, ampm, CX, y + 50, MONO, 9, C.fg, 1, 2, 'c'); dy = 70 end
    -- 3 letras, no 3 bytes: "mié" lleva una é de 2 bytes y cortarla rompía el dibujo cada segundo
    local wd = conky_parse('${time %a}'):gsub('%.', '')
    local cut = utf8.offset(wd, 4)
    if cut then wd = wd:sub(1, cut - 1) end
    local d = up(wd) .. ' ' .. os.date('%d')
    text(cr, d, CX, y + dy, MONO, 9, h and C.fg or C.grey, 1, 1.5, 'c')
    zone(y - 36, y + 76, { left = 'pkill -x yad || yad --calendar --no-buttons --undecorated --close-on-unfocus '
        .. '--posx=100 --posy=' .. math.floor(y - 30) .. ' --title=glyph-cal --class=glyph-cal' })
end

-- iconos de estado, de abajo hacia arriba (mismo orden que la barra de Glyph en la laptop):
-- apagar · volumen · bluetooth · idioma · red · perfil de energía · notificaciones
-- encima quedan los iconos de apps (stalonetray, ver ~/.config/glyph/stalonetrayrc)
local STATUS_STEP = 38
local function status_items()
    local items = {}
    items[#items + 1] = { cp = 0xF0425, act = { left = S .. 'power.sh', right = S .. 'lock.sh' } }
    local v = vol()
    items[#items + 1] = { cp = v.mute and 0xF075F or v.v < 34 and 0xF057F or v.v < 67 and 0xF0580 or 0xF057E,
                          hex = v.mute and C.mute or nil, label = not v.mute and tostring(v.v) or nil,
                          act = { left = S .. 'osd.sh vol mute', right = 'pavucontrol',
                                  up = S .. 'osd.sh vol up', down = S .. 'osd.sh vol down' } }
    local b = bt()
    if not b.none then
        items[#items + 1] = { cp = not b.on and 0xF00B2 or b.conn and 0xF00B1 or 0xF00AF, hex = not b.on and C.mute or nil,
                              act = { left = 'blueman-manager', right = 'bluetoothctl power ' .. (b.on and 'off' or 'on') } }
    end
    items[#items + 1] = { text = layout(), act = { left = 'glyph-python ~/.config/glyph/panels.py prefs' } }
    local nt = net()
    items[#items + 1] = { cp = nt.wifi and (nt.up and 0xF05A9 or 0xF05AA) or (nt.up and 0xF0200 or 0xF0202),
                          hex = not nt.up and C.red or nil,
                          act = { left = 'nm-connection-editor', right = 'kitty --class nmtui -e nmtui' } }
    local p = profile()
    if p ~= '' then
        local nxt = p == 'power-saver' and 'balanced' or p == 'balanced' and 'performance' or 'power-saver'
        items[#items + 1] = { cp = p == 'performance' and 0xF0E7 or p == 'power-saver' and 0xF032A or 0xF140B,
                              hex = p == 'performance' and C.fg or nil, act = { left = 'powerprofilesctl set ' .. nxt } }
    end
    local n = notif()
    items[#items + 1] = { cp = n.dnd and 0xF009B or 0xF009A, badge = (not n.dnd and n.n > 0),
                          act = { left = 'glyph-python ~/.config/glyph/panels.py quick', right = 'dunstctl set-paused toggle' } }
    return items
end

local function draw_status(cr, items, ybottom)
    local y, step = ybottom, STATUS_STEP
    for _, it in ipairs(items) do
        local h = hovered(y - 20, y + 14)
        local hex = it.hex or (h and C.fg or C.grey)
        if h and it.hex == C.mute then hex = C.grey end
        if it.text then
            text(cr, it.text, CX, y, MONO, 10, h and C.fg or C.grey, 1, 1.5, 'c')
        elseif it.label and h then
            text(cr, it.label, CX, y + 1, MONO, 11, C.fg, 1, 0, 'c')   -- al pasar: el número de volumen
        else
            icon(cr, it.cp, y + 2, hex)
        end
        if it.badge then dot(cr, CX + 9, y - 13, 3, C.red, 1) end
        zone(y - 20, y + 14, it.act)
        y = y - step
    end
end

-- ── principal ────────────────────────────────────────────────────────────────
-- capa fija (fondo, logo, reloj, iconos): se redibuja 1 vez por segundo o al pasar el ratón/hacer clic;
-- en cada cuadro solo se pegan esa capa y los puntos de escritorio (así 25 fps cuestan poco)
local static = { surface = nil, t = -1, hover = false, zones = {}, nws = 0 }

-- ── bandeja de iconos (stalonetray): cuántos iconos tiene, colocarla y revivirla si se cierra ──
local TRAY_SLOT, TRAY_X = 30, CX - 15
local TRAY_CONF = HOME .. '/.config/glyph/stalonetrayrc'
local function tray_count()
    return every('tray_n', 3, function()
        local h = tonumber(sh("xdotool search --classname stalonetray getwindowgeometry 2>/dev/null"
            .. " | awk '/Geometry/{split($2,a,\"x\"); print a[2]; exit}'")) or 0
        return math.floor((h + 2) / TRAY_SLOT)
    end) or 0
end
local tray_y_set = nil
local function place_tray(y)
    every('tray_alive', 10, function()
        if sh('pgrep -x stalonetray') == '' then run('stalonetray -c ' .. TRAY_CONF); tray_y_set = nil end
        return true
    end)
    if y ~= tray_y_set then
        tray_y_set = y
        run(string.format("sleep 0.3; i3-msg -q '[class=\"stalonetray\"] move position %d px %d px'", TRAY_X, y))
    end
end

-- alturas de la barra según lo que contiene; la píldora queda centrada en vertical
local L = {}
local function compute_layout(H, n_ws, n_tray, n_status)
    local ws_end = 82 + (n_ws - 1) * WS_STEP
    local clock = ws_end + 58
    local tray = clock + 72 + 18
    local tray_end = n_tray > 0 and tray + n_tray * TRAY_SLOT or tray - 12
    local first = tray_end + 30
    local last = first + (n_status - 1) * STATUS_STEP
    local total = last + 34
    local top = math.max(10, math.floor((H - total) / 2))
    L = { top = top, total = total, logo = top + 30, ws = top + 82, clock = top + clock,
          tray = top + tray, status_bottom = top + last }
end

local function redraw_static(W, H)
    if not static.surface then static.surface = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, W, H) end
    local cr = cairo_create(static.surface)
    cairo_set_operator(cr, CAIRO_OPERATOR_CLEAR); cairo_paint(cr)
    cairo_set_operator(cr, CAIRO_OPERATOR_OVER)
    cairo_set_antialias(cr, CAIRO_ANTIALIAS_BEST)
    zones = {}
    local items = status_items()
    static.nws = #workspaces()
    compute_layout(H, static.nws, tray_count(), #items)
    rrect(cr, X, L.top, W_PILL, L.total, W_PILL / 2)
    col(cr, C.s1, 0.82); cairo_fill_preserve(cr)
    col(cr, C.s2, 1); cairo_set_line_width(cr, 1); cairo_stroke(cr)
    draw_logo(cr, L.logo)
    draw_clock(cr, L.clock)
    draw_status(cr, items, L.status_bottom)
    place_tray(L.tray)
    static.zones = zones
    static.dirty = true
    cairo_destroy(cr)
end

function conky_glyph_bar()
    if conky_window == nil then return end
    local W, H = conky_window.width, math.min(conky_window.height, 1080)
    local t, hv = os.time(), hover_y
    if t ~= static.t or hv ~= static.hover or #workspaces() ~= static.nws then
        static.t, static.hover = t, hv
        redraw_static(W, H)
    end
    local cs = cairo_xlib_surface_create(conky_window.display, conky_window.drawable, conky_window.visual,
                                         conky_window.width, conky_window.height)
    -- la capa fija se copia a un pixmap del servidor X solo cuando cambia (1 vez/s): antes se subía
    -- la imagen entera (92×1080) en cada cuadro, 25 veces por segundo, y Xorg se comía un núcleo
    if static.dirty or not static.xsurf then
        if not static.xsurf then
            static.xsurf = cairo_surface_create_similar(cs, CAIRO_CONTENT_COLOR_ALPHA, W, H)
        end
        local xc = cairo_create(static.xsurf)
        cairo_set_operator(xc, CAIRO_OPERATOR_SOURCE)
        cairo_set_source_surface(xc, static.surface, 0, 0)
        cairo_paint(xc)
        cairo_destroy(xc)
        static.dirty = false
    end
    local cr = cairo_create(cs)
    cairo_set_source_surface(cr, static.xsurf, 0, 0)
    cairo_set_operator(cr, CAIRO_OPERATOR_SOURCE)   -- copia directa: la ventana está vacía, mezclar no aporta y cuesta
    cairo_paint(cr)
    cairo_set_operator(cr, CAIRO_OPERATOR_OVER)
    cairo_set_antialias(cr, CAIRO_ANTIALIAS_BEST)
    zones = {}
    for _, z in ipairs(static.zones) do zones[#zones + 1] = z end
    draw_workspaces(cr, L.ws or 116)
    set_interval((pill.moving or hover_y) and FAST or IDLE)
    cairo_destroy(cr)
    cairo_surface_destroy(cs)
end

function conky_glyph_bar_mouse(ev)
    if ev.type == 'mouse_move' then hover_y = ev.y; return false end
    if ev.type == 'mouse_leave' then hover_y = nil; return false end
    local z
    for _, zz in ipairs(zones) do if ev.y >= zz.y1 and ev.y <= zz.y2 then z = zz end end
    if ev.type == 'button_down' then
        local cmd = z and z.a[ev.button]
        if cmd then run(cmd); for k in pairs(stamp) do stamp[k] = nil end; static.t = -1; return true end
    elseif ev.type == 'mouse_scroll' then
        if z and z.a[ev.direction] then run(z.a[ev.direction]); refresh('vol'); return true end
        run(S .. 'ws-scroll.sh ' .. (ev.direction == 'up' and 'prev' or 'next'))
        return true
    end
    return false
end
