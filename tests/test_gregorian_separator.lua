-- Regression: the Gregorian weekday/date separator is white while the
-- clock/weather separator retains its configured accent.
-- Task 14: Worldline Gregorian hover, fixed row geometry and independent
-- weather hover zones. Run: texlua tests/test_gregorian_hover.lua
package.preload.cairo = function() return true end
local root = (debug.getinfo(1, 'S').source:match('^@(.*/)') or './tests/') .. '../'
local real_dofile, real_time = dofile, os.time
local Prayer_Data = real_dofile(root .. 'lib/Prayer_Data.lua')
local Notify = real_dofile(root .. 'lib/Notify.lua')
local schedule = {
    Fajr='05:00', Sunrise='06:30', Dhuhr='12:00', Asr='15:00',
    Maghrib='17:15', Isha='18:45', Midnight='00:30', Lastthird='02:15',
}
local hijri = {day='12', month={number=7}, year='1448'}
Prayer_Data.get = function()
    return {timings=schedule, date={hijri=hijri}}
end
Prayer_Data.ensure_dates = function() end

_G.CAIRO_FONT_SLANT_NORMAL, _G.CAIRO_FONT_WEIGHT_NORMAL = 0, 0
_G.CAIRO_LINE_CAP_ROUND, _G.CAIRO_LINE_JOIN_ROUND = 0, 0
_G.cairo_text_extents_t = {create=function() return {} end}
local captured, rectangles, gradients = {}, {}, {}
_G.cairo_create = function() return {font=20, color={1,1,1,1}} end
_G.cairo_set_font_size = function(cr, size) cr.font=size end
_G.cairo_select_font_face = function() end
_G.cairo_text_extents = function(cr, value, ext)
    ext.x_advance = #tostring(value) * cr.font * 0.5
    ext.y_bearing = -cr.font * 0.8
    ext.height = cr.font
end
_G.cairo_set_source_rgba = function(cr, r,g,b,a) cr.color={r,g,b,a} end
_G.cairo_move_to = function(cr, x,y) cr.x,cr.y=x,y end
_G.cairo_show_text = function(cr, value)
    captured[#captured+1] = {text=tostring(value),x=cr.x,y=cr.y,
        font=cr.font,color=cr.color}
end
_G.cairo_rectangle = function(cr,x,y,w,h)
    rectangles[#rectangles+1] = {x=x,y=y,w=w,h=h,color=cr.color}
end
_G.cairo_fill = function() end
_G.cairo_set_line_width = function() end
_G.cairo_line_to = function() end
_G.cairo_stroke = function() end
_G.cairo_pattern_create_linear = function()
    local pattern = {stops={}}
    gradients[#gradients+1] = pattern
    return pattern
end
_G.cairo_pattern_add_color_stop_rgba = function(pattern, position, r, g, b, a)
    pattern.stops[#pattern.stops+1] = {position, r, g, b, a}
end
_G.cairo_set_source = function() end
_G.cairo_pattern_destroy = function() end
_G.cairo_destroy = function() end
local surface = {acquire=function() return {} end, release=function() end}
local Weather = {get=function() return nil end}
local Icons = {code=function() return 0 end, draw=function() end}
local weather_mode = 'date_only'
local scale = 1
local fake_settings = {
    get=function(_, _, fallback) return fallback end,
    scale=function() return scale end,
    date_weather_mode=function() return weather_mode end,
    boolean=function(_, _, fallback) return fallback end,
    number=function(_, key, fallback)
        local values = {
            hijri_offset_days=0,
            date_weather_hover_failsafe_seconds=0,
            date_weather_clock_size=145,
            date_weather_hover_temp_size=82,
            date_weather_icon_size=72,
            date_weather_icon_dx=0,
            date_weather_icon_dy=0,
        }
        return values[key] or fallback or 0
    end,
}
local fake_notify = {
    crossed=function() return false end,
    send_once=function() return false end,
}
_G.dofile = function(path)
    if path:match('lib/Prayer_Data%.lua$') then return Prayer_Data end
    if path:match('lib/Notify%.lua$') then return fake_notify end
    if path:match('lib/Surface%.lua$') then return surface end
    if path:match('lib/Settings%.lua$') then return fake_settings end
    if path:match('lib/Weather_Data%.lua$') then return Weather end
    if path:match('lib/Weather_Icons%.lua$') then return Icons end
    return real_dofile(path)
end

local now
os.time = function(parts)
    if parts then return real_time(parts) end
    return now
end
local function at(y,m,d,h,mi)
    return real_time{year=y,month=m,day=d,hour=h or 12,min=mi or 0,sec=0}
end
_G.conky_window = {width=720,height=360}

local function reset_capture()
    captured, rectangles, gradients = {}, {}, {}
end

local function draw_with_mode(mode)
    weather_mode = mode
    now = at(2026, 11, 26, 12, 30)
    assert(loadfile(root .. 'widgets/Hijri_Date.lua'))()
    reset_capture()
    conky_main()
end

local function check_gradient(pattern, r, g, b, label)
    local stops = assert(pattern, label .. ' missing').stops
    assert(#stops == 4, label .. ' expected four gradient stops')
    for _, stop in ipairs(stops) do
        assert(math.abs(stop[2] - r) < 0.001 and
            math.abs(stop[3] - g) < 0.001 and
            math.abs(stop[4] - b) < 0.001,
            label .. ' has unexpected RGB')
    end
    assert(stops[1][5] == 0 and stops[4][5] == 0 and
        stops[2][5] == 0.58 and stops[3][5] == 0.58,
        label .. ' fade/opacity changed')
end

draw_with_mode('date_only')
assert(#gradients == 1, 'date_only must draw only Gregorian separator')
check_gradient(gradients[1], 1, 1, 1, 'Gregorian separator')

draw_with_mode('date_and_weather')
assert(#gradients == 2, 'date+weather must draw two separators')
check_gradient(gradients[1], 0xef/255, 0xb4/255, 0x6f/255,
    'clock/weather separator')
check_gradient(gradients[2], 1, 1, 1, 'Gregorian separator')

_G.dofile, os.time = real_dofile, real_time
print('Gregorian separator stays white; clock/weather accent and fades preserved')
