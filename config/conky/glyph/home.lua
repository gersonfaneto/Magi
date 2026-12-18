-- GLYPH · Home para conky (Cairo). Negro, puntos blancos, un solo rojo.
-- Coordenadas de pantalla 1920x1080; la ventana empieza en x=92 (a la derecha de la barra) y se traslada.
-- Widgets en cuadrícula ("bento") como el Home de Quickshell: celdas de 220 px con 20 de separación,
-- de izquierda a derecha y hasta 3 filas. Cuáles y en qué orden: Prefs (Super+I) → HOME.
-- Rendimiento: lo estático se dibuja 1 vez por segundo en una capa guardada; cada cuadro (~15 fps) solo se
-- pega esa capa y se dibujan el gato y el visualizador. Con ventanas tapando el escritorio no se dibuja nada.
dofile(os.getenv('HOME') .. '/.config/conky/glyph/common.lua')

-- ── datos (con caché para no lanzar procesos cada segundo) ───────────────────
local cache, stamp = {}, {}
local function every(key, secs, fn)
    local now = os.time()
    if not stamp[key] or now - stamp[key] >= secs then
        stamp[key] = now
        local ok, v = pcall(fn)
        if ok then cache[key] = v end
    end
    return cache[key]
end

local function sh(cmd)
    local p = io.popen('exec </dev/null; timeout 2 ' .. cmd .. ' 2>/dev/null')
    if not p then return '' end
    local out = p:read('*a') or ''
    p:close()
    return (out:gsub('%s+$', ''))
end

local function readline(path)
    local f = io.open(path)
    if not f then return nil end
    local l = f:read('*l'); f:close()
    return l
end

local USER = os.getenv('USER') or ''

local function weather()
    -- refresca en segundo plano (curl puede tardar) y lee la caché
    every('weather_fetch', 900, function() os.execute(DIR .. 'weather.sh >/dev/null 2>&1 &') end)
    return every('weather', 20, function()
        local l = readline(HOME .. '/.cache/glyph/weather')
        if not l or l == '' then return nil end
        local t, d, mn, mx, code = l:match('([^|]*)|([^|]*)|([^|]*)|([^|]*)|?([^|]*)')
        return t and { t = t, d = d, mn = mn, mx = mx, code = tonumber(code) } or nil
    end)
end

local function gpu()
    return every('gpu', 3, function()
        -- la GT 710 responde "[N/A]" al uso: entonces u = nil y se usa la temperatura
        local u, t = sh('nvidia-smi --query-gpu=utilization.gpu,temperature.gpu --format=csv,noheader,nounits')
            :match('^%s*([^,]*),%s*(%d+)')
        return { u = tonumber(u), t = tonumber(t) or 0 }
    end) or { t = 0 }
end

local function media()
    return every('media', 2, function()
        local l = sh("playerctl metadata --format '{{status}}|{{playerName}}|{{title}}|{{artist}}|{{position}}|{{mpris:length}}'")
        local st, pl, ti, ar, pos, len = l:match('^([^|]*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)')
        if not st or st == '' then return nil end
        return { st = st, pl = pl, ti = ti, ar = ar, pos = tonumber(pos) or 0, len = tonumber(len) or 0 }
    end)
end

local function volume()
    return every('vol', 1, function()
        local v = tonumber(sh('pactl get-sink-volume @DEFAULT_SINK@'):match('(%d+)%%')) or 0
        local m = sh('pactl get-sink-mute @DEFAULT_SINK@'):match('yes') ~= nil
        return { v = v, mute = m }
    end) or { v = 0, mute = false }
end

local function notifs()
    return every('notifs', 5, function() return tonumber(sh('dunstctl count history')) or 0 end) or 0
end

local cpu_hist = {}
local function cpu_sample(v)
    cpu_hist[#cpu_hist + 1] = v
    while #cpu_hist > 60 do table.remove(cpu_hist, 1) end
end

-- iconos del clima (Nerd Font) según el código de wttr.in
local function weather_icon(code)
    local sets = {
        { 0xF0593, { 200, 386, 389, 392, 395 } },
        { 0xF0598, { 179, 182, 185, 227, 230, 281, 284, 311, 314, 317, 320, 323, 326, 329, 332, 335, 338, 350, 362, 365, 368, 371, 374, 377 } },
        { 0xF0596, { 299, 302, 305, 308, 356, 359 } },
        { 0xF0597, { 176, 263, 266, 293, 296, 353 } },
        { 0xF0591, { 143, 248, 260 } },
        { 0xF0590, { 119, 122 } },
        { 0xF0595, { 116 } },
    }
    for _, s in ipairs(sets) do
        for _, c in ipairs(s[2]) do if c == code then return s[1] end end
    end
    return 0xF0599
end

local function nf(cp) return utf8.char(cp) end
local ICON = 'JetBrainsMono Nerd Font'

-- ── reloj y saludo ───────────────────────────────────────────────────────────
local X0 = 150

local function draw_clock(cr)
    -- dos puntos atenuados entre horas y minutos, como en Glyph; sin AM/PM (igual que la laptop)
    local hh, mm = clock_parts(prefs().shell.clock_24h)
    local x = X0 - 12
    x = x + text(cr, hh, x, 330, DOTS, 236, C.fg, 1, 6) + 6
    x = x + text(cr, ':', x, 330, DOTS, 236, C.mute, 0.9, 0) + 6
    text(cr, mm, x, 330, DOTS, 236, C.fg, 1, 6)
    local d = up(conky_parse('${time %A}') .. '  ·  ' .. os.date('%d') .. ' ' .. conky_parse('${time %B}') ..
        '  ·  semana ' .. tonumber(os.date('%V')))
    text(cr, d, X0, 400, MONO, 14, C.grey, 1, 3)
end

local function draw_greeting(cr, w)
    local h = tonumber(os.date('%H'))
    local g = h < 6 and 'Buenas noches,' or h < 12 and 'Buenos días,' or h < 20 and 'Buenas tardes,' or 'Buenas noches,'
    text(cr, g, X0 - 4, 560, SANS_L, 72, C.fg, 1, 0)
    text(cr, USER .. '.', X0 - 4, 645, SANS_L, 72, C.grey, 1, 0)
    -- campana · notificaciones   icono del clima · temperatura y estado
    local n = notifs()
    local x = X0
    x = x + text(cr, nf(0xF009A), x, 690, ICON, 14, n > 0 and C.fg or C.grey, 1, 0) + 10
    x = x + text(cr, up(n == 0 and 'sin notificaciones' or n .. (n == 1 and ' notificación' or ' notificaciones')),
        x, 688, MONO, 12, C.grey, 1, 2.5) + 36
    if w then
        x = x + text(cr, nf(weather_icon(w.code)), x, 690, ICON, 15, C.grey, 1, 0) + 10
        text(cr, up(w.t .. '°  ' .. w.d), x, 688, MONO, 12, C.grey, 1, 2.5, 'l', 1080 - x)
    end
end

-- ── widgets ──────────────────────────────────────────────────────────────────
-- zonas clicables (en coordenadas de pantalla): { x1, y1, x2, y2, comando }
zones = {}

local function ring(cr, x, y, frac, value, label, cp, hot)
    local cx, cy = x + 110, y + 110
    circle_card(cr, cx, cy, 110)
    dot_ring(cr, cx, cy, 92, 48, math.max(0, math.min(frac, 1)), 2.6)
    local dy = 0
    if cp then
        text(cr, nf(cp), cx, cy - 26, ICON, 22, C.fg, 1, 0, 'c'); dy = 18
    end
    text(cr, tostring(value), cx, cy + 14 + dy, DOTS, 54, hot and C.red or C.fg, 1, 2, 'c')
    text(cr, up(label), cx, cy + 44 + dy, MONO, 10, C.grey, 1, 2.5, 'c')
end

local function draw_weather(cr, w, x, y)
    local cx, cy = x + 110, y + 110
    circle_card(cr, cx, cy, 110)
    if not w then
        text(cr, '--°', cx, cy + 22, DOTS, 62, C.mute, 1, 2, 'c')
        text(cr, 'SIN DATOS', cx, cy + 58, MONO, 10, C.grey, 1, 2.5, 'c')
        return
    end
    text(cr, nf(weather_icon(w.code)), cx, cy - 22, ICON, 46, C.fg, 1, 0, 'c')
    text(cr, w.t .. '°', cx, cy + 40, DOTS, 54, C.fg, 1, 2, 'c')
    text(cr, up(w.d), cx, cy + 66, MONO, 9, C.grey, 1, 2, 'c', 160)
end

local function draw_calendar(cr, x, y)
    card(cr, x, y, 220, 220, 40)
    text(cr, up(conky_parse('${time %B}')), x + 26, y + 40, MONO, 11, C.grey, 1, 3)
    text(cr, os.date('%d'), x + 22, y + 146, DOTS, 104, C.fg, 1, 4)
    local wd = tonumber(os.date('%u')) -- 1 = lunes
    for i, n in ipairs({ 'L', 'M', 'X', 'J', 'V', 'S', 'D' }) do
        local cx = x + 32 + (i - 1) * 26
        local now = i == wd
        text(cr, n, cx, y + 186, MONO, 11, now and C.fg or C.mute, 1, 0, 'c')
        if now then col(cr, C.fg, 1); cairo_rectangle(cr, cx - 5, y + 194, 10, 2); cairo_fill(cr) end
    end
end

-- disco de puntos (portada de música estilo Glyph): más brillante si suena
local function dot_disc(cr, cx, cy, r, playing, t)
    local step = 7
    for yy = -r, r, step do
        for xx = -r, r, step do
            local d = math.sqrt(xx * xx + yy * yy)
            if d <= r then
                local wave = playing and (0.5 + 0.5 * math.sin(d / 9 - t * 2)) or 0.35
                local a = (1 - d / r) * 0.55 + 0.25
                dot(cr, cx + xx, cy + yy, 1.2 + 1.3 * wave, C.fg, a * (playing and 1 or 0.45))
            end
        end
    end
end

local function draw_media(cr, m, x, y, w, h)
    card(cr, x, y, w, h, 40)
    local playing = m and m.st == 'Playing'
    dot_disc(cr, x + 108, y + h / 2, 80, playing, os.time())
    local tx = x + 216
    local tw = w - tx + x - 26
    if not m then
        text(cr, 'NADA SONANDO', tx, y + 52, MONO, 10, C.grey, 1, 3)
        text(cr, 'Silencio.', tx, y + 98, SANS_M, 26, C.fg, 1, 0)
        text(cr, 'abre algo para escuchar', tx, y + 124, SANS, 14, C.grey, 1, 0, 'l', tw)
        dot_line(cr, tx, y + 156, tw, 24, 0)
        return
    end
    text(cr, up('sonando  ·  ' .. (m.pl ~= '' and m.pl or 'reproductor')), tx, y + 52, MONO, 10, C.grey, 1, 3, 'l', tw)
    text(cr, m.ti ~= '' and m.ti or 'Sin título', tx, y + 92, SANS_M, 26, C.fg, 1, 0, 'l', tw)
    text(cr, m.ar, tx, y + 116, SANS, 15, C.grey, 1, 0, 'l', tw)
    dot_line(cr, tx, y + 146, tw, 24, m.len > 0 and math.min(m.pos / m.len, 1) or 0)
    -- controles: anterior · pausa/play (rojo) · siguiente
    local cy = y + 186
    zones[#zones + 1] = { tx - 4, cy - 20, tx + 30, cy + 20, 'playerctl previous' }
    zones[#zones + 1] = { tx + 34, cy - 26, tx + 86, cy + 26, 'playerctl play-pause' }
    zones[#zones + 1] = { tx + 90, cy - 20, tx + 124, cy + 20, 'playerctl next' }
    text(cr, nf(0xF04AE), tx + 12, cy + 7, ICON, 18, C.grey, 1, 0, 'c')
    dot(cr, tx + 60, cy, 26, C.red, 1)
    text(cr, nf(playing and 0xF03E4 or 0xF040A), tx + 60, cy + 9, ICON, 22, C.fg, 1, 0, 'c')
    text(cr, nf(0xF04AD), tx + 108, cy + 7, ICON, 18, C.grey, 1, 0, 'c')
end

local function draw_system(cr, g, x, y, w, h)
    card(cr, x, y, w, h, 40)
    local cpu = tonumber(conky_parse('${cpu cpu0}')) or 0
    local mem = conky_parse('${mem}'):gsub('iB', ''):gsub('%.', ',')
    local disk = conky_parse('${fs_used_perc /}')
    local cols = { { 'CPU', cpu .. '%' }, { 'MEM', mem }, { 'GPU', g.t .. '°' }, { 'DISCO', disk .. '%' } }
    for i, c in ipairs(cols) do
        local cx = x + 34 + ((i - 1) % 2) * 140
        local cy = y + 50 + math.floor((i - 1) / 2) * 84
        text(cr, c[1], cx, cy, MONO, 10, C.grey, 1, 3)
        text(cr, c[2], cx - 2, cy + 44, DOTS, 40, C.fg, 1, 2)
    end
    -- historial de CPU: matriz de puntos (2 s por columna)
    local gx, gy, cols_n, rows_n, sp = x + 344, y + 92, 28, 7, 11.5
    text(cr, 'CPU  ·  60 S', gx, y + 72, MONO, 10, C.grey, 1, 3)
    for c = 0, cols_n - 1 do
        local i1 = #cpu_hist - (cols_n - 1 - c) * 2
        local v = ((cpu_hist[i1] or 0) + (cpu_hist[i1 - 1] or 0)) / 2
        local lit = math.floor(v / 100 * rows_n + 0.5)
        for r = 0, rows_n - 1 do
            local on = (rows_n - r) <= lit
            dot(cr, gx + c * sp, gy + r * sp, on and 2.5 or 1.7, on and C.fg or C.s3, 1)
        end
    end
    dot_line(cr, gx, gy + rows_n * sp + 8, (cols_n - 1) * sp, cols_n, 1)
    cpu_sample(cpu)
end

-- gato: fotogramas de cat.gif como matriz de puntos (se anima en la capa rápida)
local CAT = (function()
    local ok, t = pcall(dofile, DIR .. 'cat.lua')
    return ok and t or nil
end)()
local cat_frame = 0

local function draw_cat(cr, x, y)
    card(cr, x, y, 220, 220, 40)
    if not CAT then return end
    -- fotograma según el tiempo real (no según cuántas veces se dibuja): misma velocidad a cualquier fps
    local fr = CAT.frames[math.floor(conky_parse('${updates}') * 0.1 / CAT.delay) % #CAT.frames + 1]
    local n, pitch = CAT.size, 6
    local ox, oy = x + 110 - (n - 1) * pitch / 2, y + 110 - (n - 1) * pitch / 2
    for j = 0, n - 1 do
        for i = 0, n - 1 do
            local ch = fr:sub(j * n + i + 1, j * n + i + 1)
            if ch == ' ' then
                dot(cr, ox + i * pitch, oy + j * pitch, 1.3, C.s3, 1)
            else
                local v = 0.35 + 0.65 * tonumber(ch) / 9
                dot(cr, ox + i * pitch, oy + j * pitch, 1.2 + 1.4 * v, C.fg, v)
            end
        end
    end
end

-- visualizador: cava como matriz de puntos en un círculo (graves al centro, agudos a los lados;
-- las barras crecen desde el medio hacia arriba y abajo). Lo alimenta ~/.config/glyph/cava-feed.py
local CAVA_FILE = '/dev/shm/glyph-cava-' .. USER
local function draw_cava(cr, x, y)
    local cx, cy = x + 110, y + 110
    circle_card(cr, cx, cy, 110)
    local bars = {}
    local l = readline(CAVA_FILE) or ''
    for v in l:gmatch('(%d+)') do bars[#bars + 1] = tonumber(v) / 100 end
    for gy = -7, 7 do
        for gx = -7, 7 do
            local half = math.floor(math.sqrt(7.5 * 7.5 - gx * gx))
            if math.abs(gy) <= half then
                local v = bars[math.abs(gx) + 1] or 0
                local on = math.abs(gy) < v * (half + 1)
                dot(cr, cx + gx * 12, cy + gy * 12, on and 4 or 3.2, on and C.fg or C.s3, 1)
            end
        end
    end
end

-- ── cuadrícula ───────────────────────────────────────────────────────────────
local KINDS = { system = 3, player = 2, cat = 1, cava = 1, volume = 1, ram = 1, cpu = 1, gpu = 1, disk = 1,
                weather = 1, calendar = 1 }
local LIVE = { cat = true, cava = true }      -- se dibujan en cada cuadro

local function layout(widgets)
    local out, r, c = {}, 0, 0
    for _, id in ipairs(widgets or {}) do
        local w = KINDS[id]
        if w then
            if c + w > 3 then r = r + 1; c = 0 end
            if r > 2 then break end
            out[#out + 1] = { id = id, x = 1140 + c * 240, y = 150 + r * 240 }
            c = c + w
        end
    end
    return out
end

local function draw_widget(cr, it, w, g)
    local id, x, y = it.id, it.x, it.y
    if id == 'system' then draw_system(cr, g, x, y, 700, 220)
    elseif id == 'player' then draw_media(cr, media(), x, y, 460, 220)
    elseif id == 'weather' then draw_weather(cr, w, x, y)
    elseif id == 'calendar' then draw_calendar(cr, x, y)
    elseif id == 'volume' then
        local v = volume()
        ring(cr, x, y, v.mute and 0 or v.v / 100, v.mute and 0 or v.v, v.mute and 'mudo' or 'volumen', v.mute and 0xF075F or 0xF057E)
    elseif id == 'ram' then
        local p = tonumber(conky_parse('${memperc}')) or 0
        ring(cr, x, y, p / 100, p, 'ram %')
    elseif id == 'cpu' then
        local p = tonumber(conky_parse('${cpu cpu0}')) or 0
        ring(cr, x, y, p / 100, p, 'cpu %')
    elseif id == 'disk' then
        local p = tonumber(conky_parse('${fs_used_perc /}')) or 0
        ring(cr, x, y, p / 100, p, 'disco %')
    elseif id == 'gpu' then
        if g.u then ring(cr, x, y, g.u / 100, g.u, 'gpu  ·  ' .. g.t .. '°')
        else ring(cr, x, y, g.t / 100, g.t .. '°', 'gpu  ·  temp', nil, g.t >= 85) end
    end
end

local cur_interval
local function set_interval(v)
    if v ~= cur_interval and conky_set_update_interval then conky_set_update_interval(v); cur_interval = v end
end

-- ── capas ────────────────────────────────────────────────────────────────────
local static = { surface = nil, w = 0, h = 0, t = -1, items = {} }

local function home_visible()
    -- lo escribe bar-gaps.py: 1 si el escritorio visible del monitor principal no tiene ventanas en mosaico
    local v = readline('/tmp/glyph-home-visible-' .. USER)
    return v ~= '0'
end

local function redraw_static(W, H)
    if not static.surface or static.w ~= W or static.h ~= H then
        if static.surface then cairo_surface_destroy(static.surface) end
        if static.xsurf then cairo_surface_destroy(static.xsurf); static.xsurf = nil end
        static.surface = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, W, H)
        static.w, static.h = W, H
    end
    local cr = cairo_create(static.surface)
    cairo_set_operator(cr, CAIRO_OPERATOR_CLEAR); cairo_paint(cr)
    cairo_set_operator(cr, CAIRO_OPERATOR_OVER)
    cairo_set_antialias(cr, CAIRO_ANTIALIAS_BEST)
    cairo_translate(cr, -BAR_W, 0)
    zones = {}
    local w, g = weather(), gpu()
    draw_clock(cr)
    draw_greeting(cr, w)
    static.items = layout(prefs().home.widgets)
    for _, it in ipairs(static.items) do
        if not LIVE[it.id] then draw_widget(cr, it, w, g) end
    end
    static.dirty = true
    cairo_destroy(cr)
end

-- ── principal ────────────────────────────────────────────────────────────────
function conky_glyph_home()
    if conky_window == nil then return end
    if not prefs().home.show or not home_visible() then
        static.t = -1                         -- al volver a verse, redibujar todo
        -- oculto: 2 cuadros/s bastan para notar que vuelve a verse. Antes seguía a 10 fps y cada
        -- cuadro (aunque vacío) obligaba a picom a recomponer toda la pantalla: ~15 % de la GPU
        set_interval(0.5)
        return
    end
    set_interval(0.1)
    local W, H = conky_window.width, conky_window.height
    local now = os.time()
    if now ~= static.t then
        static.t = now
        redraw_static(W, H)
    end
    local cs = cairo_xlib_surface_create(conky_window.display, conky_window.drawable, conky_window.visual, W, H)
    -- la capa fija vive en un pixmap del servidor X y solo se vuelve a subir cuando cambia (1 vez/s):
    -- subir la imagen de 1828×1080 en cada cuadro saturaba Xorg y los juegos/vídeos iban a tirones
    if static.dirty or not static.xsurf then
        if not static.xsurf then static.xsurf = cairo_surface_create_similar(cs, CAIRO_CONTENT_COLOR_ALPHA, W, H) end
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
    cairo_translate(cr, -BAR_W, 0)
    for _, it in ipairs(static.items) do
        if it.id == 'cat' then draw_cat(cr, it.x, it.y)
        elseif it.id == 'cava' then draw_cava(cr, it.x, it.y) end
    end
    cat_frame = cat_frame + 1
    cairo_destroy(cr)
    cairo_surface_destroy(cs)
end

-- ── ratón ────────────────────────────────────────────────────────────────────
-- El Home tapa el fondo del monitor principal: sin esto, el scroll y los clics sobre el escritorio
-- vacío se quedaban aquí y no llegaban a i3.
local SCRIPTS = HOME .. '/.config/i3/scripts/'
local function run(cmd) os.execute('(' .. cmd .. ') >/dev/null 2>&1 &') end

function conky_glyph_home_mouse(ev)
    if ev.type == 'mouse_scroll' then
        local d = ev.direction
        local super = ev.mods and ev.mods.super
        if d == 'left' or (super and d == 'up') then
            run(SCRIPTS .. 'ws-scroll.sh prev'); return true
        elseif d == 'right' or (super and d == 'down') then
            run(SCRIPTS .. 'ws-scroll.sh next'); return true
        end
    elseif ev.type == 'button_down' and ev.button == 'left' then
        local x, y = ev.x + BAR_W, ev.y          -- la ventana empieza tras la barra
        for _, z in ipairs(zones) do
            if x >= z[1] and x <= z[3] and y >= z[2] and y <= z[4] then run(z[5]); static.t = -1; return true end
        end
    end
    return false
end
