-- Pure geometry and palette tests for the V3 Cairo light cycle.
local base = debug.getinfo(1, 'S').source:match('^@(.*/)') or './tests/'
local Curve = dofile(base .. '../lib/Solar_Curve.lua')
local eps = 0.000001
local function approx(a, b) return math.abs(a - b) < eps end
local sr, ss = 6.5 / 24, (16 + 55 / 60) / 24
assert(Curve.valid_times(sr, ss))
assert(not Curve.valid_times(.8, .2))
assert(not Curve.valid_times(-1, .8))
assert(approx(Curve.y(sr, sr, ss), Curve.horizon_y))
assert(approx(Curve.y(ss, sr, ss), Curve.horizon_y))
assert(approx(Curve.y((sr + ss) / 2, sr, ss), Curve.horizon_y - 17))
local midnight_of_night = (ss + (1 - (ss - sr)) / 2) % 1
assert(approx(Curve.y(midnight_of_night, sr, ss), Curve.horizon_y + 19))
assert(Curve.y(0, sr, ss) > Curve.horizon_y)
assert(Curve.y(.99, sr, ss) > Curve.horizon_y)
assert(approx(Curve.x_at(0), 28) and approx(Curve.x_at(1), 352))
assert(Curve.clock == nil and Curve.phase == nil,
    'unused demonstration clock and phase labels should not remain')
local stops = Curve.stops(sr, ss)
assert(#stops >= 15, 'rich V3 color palette must be preserved')
assert(approx(stops[1].at, 0) and approx(stops[#stops].at, 1))
for i=2,#stops do assert(stops[i].at >= stops[i-1].at) end
local bright, orange, violet = false, false, false
for _, p in ipairs(stops) do
    if p.r > .95 and p.g > .95 and p.b > .70 then bright = true end
    if p.r > .95 and p.g > .45 and p.g < .8 then orange = true end
    if p.r > .4 and p.r < .8 and p.b > .5 then violet = true end
end
assert(bright and orange and violet, 'noon, amber, and purple must all be present')
assert(#Curve.stops(.9, .1)==0)
print('PASS: V3 solar curve position, midnight crossing, and palette')
