-- Offline integration: actual Prayer_Times drawing and elapsed-minute color
-- for every prayer's configured Iqama offset, including exact boundaries.
-- Run: texlua tests/test_iqama_highlight.lua
local base = debug.getinfo(1, 'S').source:match('^@(.*/)') or './tests/'
local root = base .. '../'
local real_dofile, real_time = dofile, os.time
local data = real_dofile(root .. 'lib/Prayer_Data.lua')
local timings = {
    Fajr = '05:00', Sunrise = '06:30', Dhuhr = '12:00', Asr = '15:00',
    Maghrib = '17:15', Isha = '18:45', Midnight = '00:30', Lastthird = '02:15',
}
data.get = function() return {timings = timings} end
data.ensure_dates = function() end
package.preload.cairo = function() return true end
_G.CAIRO_FONT_SLANT_NORMAL = 0
_G.CAIRO_FONT_WEIGHT_NORMAL = 0
_G.cairo_text_extents_t = {create = function() return {} end}
local noop = function() end
for _, name in ipairs({'cairo_select_font_face', 'cairo_move_to',
        'cairo_destroy', 'cairo_set_line_width', 'cairo_stroke',
        'cairo_arc', 'cairo_rectangle', 'cairo_fill'}) do _G[name] = noop end
_G.cairo_create = function() return {font = 20, color = {1, 1, 1, 1}} end
_G.cairo_set_font_size = function(cr, font) cr.font = font end
_G.cairo_set_source_rgba = function(cr, r, g, b, a) cr.color = {r, g, b, a} end
_G.cairo_text_extents = function(cr, value, extents)
    extents.x_advance = #tostring(value) * cr.font * 0.48
end
local drawn = {}
_G.cairo_show_text = function(cr, value)
    drawn[#drawn + 1] = {text = tostring(value), color = cr.color}
end
local delays = {fajr = 30, dhuhr = 15, asr = 15, maghrib = 10, isha = 20}
local visible_minutes = 60
local settings = {
    scale = function() return 1 end,
    get = function(_, _, fallback) return fallback end,
    boolean = function(_, key, fallback)
        if key == 'athan_enabled' or key == 'notifications_enabled' then return false end
        return fallback
    end,
    number = function(_, key, fallback)
        if key == 'elapsed_minutes' then return visible_minutes end
        local prayer = key:match('^iqama_(%a+)_minutes$')
        if prayer then return delays[prayer] end
        return fallback
    end,
}
local surface = {acquire = function() return {} end, release = function() end}
_G.dofile = function(path)
    if path:match('lib/Surface%.lua$') then return surface end
    if path:match('lib/Prayer_Data%.lua$') then return data end
    if path:match('lib/Settings%.lua$') then return settings end
    return real_dofile(path)
end
local now
os.time = function(parts)
    if parts then return real_time(parts) end
    return now
end
_G.conky_window = {width = 1111, height = 265}
local function start_widget()
    assert(loadfile(root .. 'widgets/Prayer_Times.lua'))()
end
local function timestamp(h, m)
    return real_time{year = 2026, month = 11, day = 26,
        hour = h, min = m, sec = 0}
end
local function assert_elapsed(name, athan, elapsed_seconds, red)
    now = athan + elapsed_seconds
    drawn = {}
    conky_main()
    local label = 'Since ' .. name
    for i, entry in ipairs(drawn) do
        if entry.text == label then
            local minutes = assert(drawn[i + 2], 'missing elapsed minutes: ' .. label)
            local expected = red and {200 / 255, 55 / 255, 55 / 255, 200 / 255}
                or {1, 1, 1, 200 / 255}
            for j = 1, 4 do
                assert(math.abs(minutes.color[j] - expected[j]) < 0.000001,
                    string.format('%s +%ds: minute color channel %d mismatch',
                        name, elapsed_seconds, j))
            end
            return
        end
    end
    error('elapsed countdown missing for ' .. label .. ' at +' .. elapsed_seconds)
end
start_widget()
local prayers = {
    {'Fajr', 5, 0, 30}, {'Dhuhr', 12, 0, 15}, {'Asr', 15, 0, 15},
    {'Maghrib', 17, 15, 10}, {'Isha', 18, 45, 20},
}
for _, p in ipairs(prayers) do
    local name, h, m, iqama = table.unpack(p)
    local athan = timestamp(h, m)
    local red_start, red_end = (iqama - 5) * 60, (iqama + 10) * 60
    assert_elapsed(name, athan, 0, false)
    assert_elapsed(name, athan, red_start - 1, false)
    assert_elapsed(name, athan, red_start, true)
    assert_elapsed(name, athan, iqama * 60, true)
    assert_elapsed(name, athan, red_end, true)
    assert_elapsed(name, athan, red_end + 1, false)
end

-- The display must use configured values, not a fixed 5–20-minute window.
delays.asr = 40
start_widget()
local asr = timestamp(15, 0)
assert_elapsed('Asr', asr, 25 * 60, false)
assert_elapsed('Asr', asr, 35 * 60, true)
assert_elapsed('Asr', asr, 50 * 60, true)
assert_elapsed('Asr', asr, 50 * 60 + 1, false)

-- Iqama may be immediate. The Since display cannot precede Athan.
delays.fajr = 0
start_widget()
assert_elapsed('Fajr', timestamp(5, 0), 0, true)
assert_elapsed('Fajr', timestamp(5, 0), 10 * 60, true)
assert_elapsed('Fajr', timestamp(5, 0), 10 * 60 + 1, false)

-- Absolute timestamps continue working when a late Isha Iqama crosses midnight.
visible_minutes = 500
delays.isha = 330  -- Isha 18:45 -> Iqama 00:15 the following day.
start_widget()
local isha = timestamp(18, 45)
assert_elapsed('Isha', isha, 325 * 60 - 1, false)
assert_elapsed('Isha', isha, 325 * 60, true)
assert_elapsed('Isha', isha, 340 * 60, true)
assert_elapsed('Isha', isha, 340 * 60 + 1, false)

for _, invalid in ipairs({-1, 2.5}) do
    delays.asr = invalid
    local ok = pcall(start_widget)
    assert(not ok, 'invalid Iqama delay must fail: ' .. invalid)
end
_G.dofile, os.time = real_dofile, real_time
print('Iqama: five prayers, exact inclusive boundaries, overrides, immediate and midnight passed')
