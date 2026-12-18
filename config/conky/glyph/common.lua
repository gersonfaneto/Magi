-- GLYPH · utilidades de dibujo compartidas por home.lua y bar.lua
require 'cairo'
pcall(require, 'cairo_xlib')

HOME = os.getenv('HOME')
DIR = HOME .. '/.config/conky/glyph/'
BAR_W = 92   -- ancho reservado para la barra (debe coincidir con bar.conf y los gaps de i3)
C = { bg = '000000', s1 = '0E0E0E', s2 = '1A1A1A', s3 = '2A2A2A', mute = '4A4A4A',
            grey = '8C8C8C', fg = 'F2F2F2', red = 'D71921' }
DOTS, MONO, SANS, SANS_L, SANS_M = 'Doto Round', 'Space Mono', 'Space Grotesk',
                                          'Space Grotesk Light', 'Space Grotesk Medium'

-- ── utilidades ───────────────────────────────────────────────────────────────
function col(cr, hex, a)
    cairo_set_source_rgba(cr, tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255,
                          tonumber(hex:sub(5, 6), 16) / 255, a or 1)
end

function up(s)
    s = s:upper()
    for a, b in pairs({ ['á'] = 'Á', ['é'] = 'É', ['í'] = 'Í', ['ó'] = 'Ó', ['ú'] = 'Ú', ['ñ'] = 'Ñ', ['ü'] = 'Ü' }) do
        s = s:gsub(a, b)
    end
    return s
end

function chars(s)
    local t = {}
    for _, cp in utf8.codes(s) do t[#t + 1] = utf8.char(cp) end
    return t
end

function font(cr, face, size)
    cairo_select_font_face(cr, face, CAIRO_FONT_SLANT_NORMAL, CAIRO_FONT_WEIGHT_NORMAL)
    cairo_set_font_size(cr, size)
end

-- ancho de un texto con espaciado entre letras
function width(cr, s, track)
    local w, ext = 0, cairo_text_extents_t:create()
    local cs = chars(s)
    for i, ch in ipairs(cs) do
        cairo_text_extents(cr, ch, ext)
        w = w + ext.x_advance + (i < #cs and (track or 0) or 0)
    end
    return w
end

-- recorta con "…" hasta que quepa en maxw
function fit(cr, s, maxw, track)
    if width(cr, s, track) <= maxw then return s end
    local cs = chars(s)
    while #cs > 1 do
        table.remove(cs)
        local t = table.concat(cs) .. '…'
        if width(cr, t, track) <= maxw then return t end
    end
    return '…'
end

-- texto: align = 'l' | 'c' | 'r'
function text(cr, s, x, y, face, size, hex, a, track, align, maxw)
    if not s or s == '' then return 0 end
    font(cr, face, size)
    track = track or 0
    if maxw then s = fit(cr, s, maxw, track) end
    local w = width(cr, s, track)
    if align == 'c' then x = x - w / 2 elseif align == 'r' then x = x - w end
    col(cr, hex, a)
    local ext = cairo_text_extents_t:create()
    for _, ch in ipairs(chars(s)) do
        cairo_move_to(cr, x, y)
        cairo_show_text(cr, ch)
        cairo_text_extents(cr, ch, ext)
        x = x + ext.x_advance + track
    end
    return w
end

function rrect(cr, x, y, w, h, r)
    cairo_new_sub_path(cr)
    cairo_arc(cr, x + w - r, y + r, r, -math.pi / 2, 0)
    cairo_arc(cr, x + w - r, y + h - r, r, 0, math.pi / 2)
    cairo_arc(cr, x + r, y + h - r, r, math.pi / 2, math.pi)
    cairo_arc(cr, x + r, y + r, r, math.pi, 3 * math.pi / 2)
    cairo_close_path(cr)
end

function card(cr, x, y, w, h, r)
    rrect(cr, x, y, w, h, r)
    col(cr, C.s1, 0.94); cairo_fill_preserve(cr)
    col(cr, C.s2, 1); cairo_set_line_width(cr, 1); cairo_stroke(cr)
end

function circle_card(cr, cx, cy, r)
    cairo_new_sub_path(cr); cairo_arc(cr, cx, cy, r, 0, 2 * math.pi)
    col(cr, C.s1, 0.94); cairo_fill_preserve(cr)
    col(cr, C.s2, 1); cairo_set_line_width(cr, 1); cairo_stroke(cr)
end

function dot(cr, x, y, r, hex, a)
    cairo_new_sub_path(cr); cairo_arc(cr, x, y, r, 0, 2 * math.pi)
    col(cr, hex, a); cairo_fill(cr)
end

-- anillo de puntos: frac encendido en blanco (desde arriba, sentido horario)
function dot_ring(cr, cx, cy, r, n, frac, size)
    local on = math.floor(n * frac + 0.5)
    for i = 0, n - 1 do
        local ang = -math.pi / 2 + i * 2 * math.pi / n
        local lit = i < on
        dot(cr, cx + r * math.cos(ang), cy + r * math.sin(ang), lit and size or size * 0.75,
            lit and C.fg or C.mute, lit and 1 or 0.6)
    end
end

-- línea de puntos de progreso
function dot_line(cr, x, y, w, n, frac)
    local on = math.floor(n * frac + 0.5)
    for i = 0, n - 1 do
        local lit = i < on
        dot(cr, x + i * w / (n - 1), y, lit and 2.4 or 1.8, lit and C.fg or C.mute, lit and 1 or 0.7)
    end
end


-- preferencias de Prefs (Super+I): ~/.config/glyph/prefs.lua, releído cada 3 s
local PREFS_DEFAULT = {
    home = { show = true, widgets = { 'system', 'cat', 'player', 'cava', 'volume', 'ram' } },
    shell = { bar_24h = false, clock_24h = true, edges = true, super_tap = true },
}
local prefs_cache, prefs_stamp = PREFS_DEFAULT, -1
function prefs()
    local t = os.time()
    if t - prefs_stamp >= 3 then
        prefs_stamp = t
        local ok, p = pcall(dofile, HOME .. '/.config/glyph/prefs.lua')
        if ok and type(p) == 'table' then
            for sec, def in pairs(PREFS_DEFAULT) do
                p[sec] = p[sec] or {}
                for k, v in pairs(def) do if p[sec][k] == nil then p[sec][k] = v end end
            end
            prefs_cache = p
        end
    end
    return prefs_cache
end

-- "H:MM" en 24 h o 12 h, más el sufijo AM/PM (vacío en 24 h)
function clock_parts(h24)
    local hr = tonumber(os.date('%H'))
    if h24 then return os.date('%H'), os.date('%M'), '' end
    return tostring((hr + 11) % 12 + 1), os.date('%M'), hr < 12 and 'AM' or 'PM'
end
