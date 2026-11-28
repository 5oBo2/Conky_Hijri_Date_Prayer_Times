-- Exercise the real Astrolabe curve renderer + Conky mouse-hook integration.
-- All Cairo/window/solar data are mocked so no running Conky is needed.
local base = debug.getinfo(1, 'S').source:match('^@(.*/)') or './tests/'
local root = base .. '../'
local real_dofile, real_time = dofile, os.time
local Curve = real_dofile(root .. 'lib/Solar_Curve.lua')
local Prayer = real_dofile(root .. 'lib/Prayer_Data.lua')
local times = {Fajr='05:00',Sunrise='06:30',Dhuhr='12:00',Asr='15:00',
    Maghrib='17:15',Isha='18:45',Lastthird='02:15'}
local lookup = {
    ['2026-11-22'] = {timings={Maghrib='17:10',Isha='18:45',Lastthird='02:12'}},
    ['2026-11-23'] = {timings=times},
    ['2026-11-24'] = {timings={Sunrise='06:32',Fajr='05:08',Maghrib='17:14',Isha='18:47'}},
}
Prayer.get = function(date) return lookup[date] end
Prayer.ensure_dates = function() end
local function ts(date, hour) return Prayer.timestamp(date, hour) end
local now = ts('2026-11-23','14:00')
os.time = function(parts) return parts and real_time(parts) or now end
local weather = {local_date='2026-11-23',
    yesterday_sunset=ts('2026-11-22','17:10'),
    sunrise=ts('2026-11-23','06:30'),sunset=ts('2026-11-23','17:15'),
    tomorrow_sunrise=ts('2026-11-24','06:32'),
    sunrise_label='06:30',sunset_label='17:15'}
local fake_weather = {get=function() return weather end}
local fake_settings = {scale=function() return 1 end,
    get=function(_,k,default)
        if k=='sun_moon_timeline_mode' then return 'curve' end
        return default
    end}
local fake_surface = {acquire=function() return {} end,release=function() end}
_G.dofile = function(path)
    if path:match('lib/Surface%.lua$') then return fake_surface end
    if path:match('lib/Weather_Data%.lua$') then return fake_weather end
    if path:match('lib/Prayer_Data%.lua$') then return Prayer end
    if path:match('lib/Settings%.lua$') then return fake_settings end
    return real_dofile(path)
end
package.preload.cairo = function() return true end
local function noop() end
for _, name in ipairs({
    'cairo_set_source_rgba','cairo_arc','cairo_fill','cairo_new_sub_path',
    'cairo_line_to','cairo_close_path','cairo_set_line_width','cairo_stroke',
    'cairo_select_font_face','cairo_set_font_size','cairo_move_to',
    'cairo_save','cairo_restore','cairo_clip','cairo_set_source',
    'cairo_pattern_destroy','cairo_set_antialias','cairo_scale',
    'cairo_translate','cairo_destroy','cairo_rectangle',
}) do _G[name] = noop end
local patterns, drawn, points, texts, radials = {}, {}, {}, {}, {}
local text_x, text_y = nil, nil
_G.cairo_move_to = function(_,x,y) text_x, text_y = x, y end
_G.cairo_arc = function(_,x,y,r)
    if math.abs(r - 4.2) < 0.0001 and y > 340 then
        points[#points+1] = {kind='now',x=x,y=y}
    elseif math.abs(r - 2.2) < 0.0001 and y > 340 then
        points[#points+1] = {kind='prayer',x=x,y=y}
    elseif (math.abs(r - 2.5) < 0.0001 or math.abs(r - 2) < 0.0001) and y > 340 then
        points[#points+1] = {kind='solar',x=x,y=y}
    end
end
_G.cairo_pattern_create_linear = function()
    local p={stops={}}; patterns[#patterns+1]=p; return p
end
_G.cairo_pattern_create_radial = function(x, _, _, _, _, radius)
    radials[#radials+1] = {x=x, radius=radius}
    return {stops={}}
end
_G.cairo_pattern_add_color_stop_rgba = function(p,at,r,g,b,a)
    p.stops[#p.stops+1] = {at=at,r=r,g=g,b=b,a=a}
end
_G.cairo_create=function() return {} end
_G.cairo_text_extents_t={create=function() return {} end}
_G.cairo_text_extents=function(_,s,ex) ex.x_advance=#s*5 end
_G.cairo_show_text=function(_,s)
    drawn[#drawn+1]=s
    texts[#texts+1]={value=s,x=text_x,y=text_y}
end
_G.CAIRO_FONT_SLANT_NORMAL=0
_G.CAIRO_FONT_WEIGHT_NORMAL=0
_G.CAIRO_FONT_WEIGHT_BOLD=1
_G.CAIRO_ANTIALIAS_BEST=0
_G.conky_window = {width=416,height=432}
real_dofile(root .. 'widgets/Sun_Moon_Astrolabe.lua')
local function has_text(part)
    for _,t in ipairs(drawn) do if t:find(part,1,true) then return true end end
    return false
end
local function frame()
    drawn,patterns,points,texts,radials = {},{},{},{},{}
    conky_main()
end
local function live_point()
    for _,p in ipairs(points) do if p.kind=='now' then return p end end
    error('curve needs a live time dot')
end
local function near(a,b) return math.abs(a-b) < .01 end
frame()
assert(near(live_point().x, Curve.x_at(14/24)), 'dot tracks local time')
-- Dawn/dusk haze must not bleed outside the curve. Keep only the smaller,
-- clipped accent glows (and the separate bright-noon bloom).
local sr_x, ss_x = Curve.x_at(6.5/24), Curve.x_at(17.25/24)
local noon_x = (sr_x + ss_x) / 2
local function radial_count(x, radius)
    local count = 0
    for _,p in ipairs(radials) do
        if near(p.x, x) and near(p.radius, radius) then count = count + 1 end
    end
    return count
end
assert(radial_count(sr_x, 35) == 0, 'external sunrise haze must be absent')
assert(radial_count(ss_x, 39) == 0, 'external sunset haze must be absent')
assert(radial_count(sr_x, 31) == 1, 'clipped sunrise accent must remain')
assert(radial_count(ss_x, 35) == 1, 'clipped sunset accent must remain')
assert(radial_count(noon_x, 48) == 1, 'bright-noon bloom must remain')
for _,p in ipairs(points) do
    assert(p.kind ~= 'solar', 'sunrise/sunset/noon decorative dots must be absent')
end
for _,removed in ipairs({'24-HOUR LIGHT CYCLE','PLAY','PAUSE','00:00','24:00',
    'DAYLIGHT','BRIGHT MIDDAY'}) do
    assert(not has_text(removed), removed .. ' should not render on the curve')
end
-- The main dial retains sunrise/sunset times; the curve must not duplicate them.
for _,entry in ipairs(texts) do
    if entry.value == '06:30' or entry.value == '17:15' then
        assert(entry.y < 300, 'solar clock labels belong on the main dial only')
    end
end
local spectrum
for _,p in ipairs(patterns) do
    if #p.stops>12 then spectrum=p end
end
assert(spectrum and #spectrum.stops>=15, 'renderer must pass the full V3 gradient to Cairo')
for i=2,#spectrum.stops do
    assert(spectrum.stops[i].at>=spectrum.stops[i-1].at)
end
-- The dial toggles prayer markers as before.
assert(conky_on_mouse({type='button_down',button='left',x=208,y=184}))
frame()
local expected = {'F','D','A','M','I','F','D','A','M','I'}
for i,name in ipairs(expected) do
    assert(drawn[#drawn-10+i]==name,'prayer markers must appear on dial and curve')
end
local prayer_dots=0
for _,p in ipairs(points) do
    if p.kind=='prayer' then
        prayer_dots=prayer_dots+1
        assert(near(p.y, Curve.horizon_y), 'prayer dots must be on the horizon')
    end
end
assert(prayer_dots==5, 'all five prayers must be attached to horizon')
local lower_labels=0
for _,entry in ipairs(texts) do
    if #entry.value==1 and entry.value:match('^[FDAMI]$')
        and near(entry.y, Curve.horizon_y+16) then
        lower_labels=lower_labels+1
    end
end
assert(lower_labels==5, 'prayer labels must appear next to horizon ticks')
-- A short click on the curve still toggles the prayer overlay.
assert(conky_on_mouse({type='button_down',button='left',x=208,y=391}))
assert(conky_on_mouse({type='button_up',button='left',x=208,y=391}))
frame()
assert(near(live_point().x, Curve.x_at(14/24)))
-- Drag middle of curve to 12:00 and keep the preview after mouse-up.
assert(conky_on_mouse({type='button_down',button='left',x=65,y=391}))
assert(conky_on_mouse({type='mouse_move',x=208,y=391}))
assert(conky_on_mouse({type='button_up',button='left',x=208,y=391}))
frame()
assert(near(live_point().x, Curve.x_at(.5)), 'scrub must update live dot without text')
-- The former demo button has no independent click target or playback state.
assert(not conky_on_mouse({type='button_down',button='left',x=352,y=364}))
frame()
assert(near(live_point().x, Curve.x_at(.5)), 'preview survives former play region')
-- Fail closed on missing solar inputs, rather than showing an invented curve.
lookup['2026-11-24']=nil
weather=nil
frame()
assert(has_text('WAITING FOR SUNRISE / SUNSET DATA'))
os.time=real_time
_G.dofile=real_dofile
print('PASS: minimal V3 curve, horizon prayer ticks, scrubbing, no playback, solar fallback')
