-- Mathematical, renderer-independent model for the compact V3 solar timeline.
-- This is a stylized daylight/night wave, NOT astronomical solar altitude.
-- Positions use civil clock fractions of the current day (0..1).
local M = {
    x = 28, width = 324, horizon_y = 374,
    day_amplitude = 17, night_amplitude = 19,
}
local PI = math.pi
local function clamp(v) return math.max(0, math.min(1, v)) end

function M.valid_times(sunrise, sunset)
    return type(sunrise) == 'number' and type(sunset) == 'number'
        and sunrise >= 0 and sunrise < sunset and sunset < 1
end

function M.y(fraction, sunrise, sunset)
    if not M.valid_times(sunrise, sunset) then return M.horizon_y end
    local t = clamp(fraction)
    if t >= sunrise and t <= sunset then
        return M.horizon_y - M.day_amplitude * math.sin(PI * (t - sunrise) / (sunset - sunrise))
    end
    local elapsed = t < sunrise and (t + 1 - sunset) or (t - sunset)
    local night = 1 - (sunset - sunrise)
    return M.horizon_y + M.night_amplitude * math.sin(PI * elapsed / night)
end

function M.x_at(fraction)
    return M.x + clamp(fraction) * M.width
end

local PALETTE = {
    night_start = { 0x29, 0x41, 0x5f },
    deep_blue = { 0x3d, 0x56, 0x7a },
    indigo = { 0x69, 0x6f, 0x9c },
    violet = { 0x72, 0x6b, 0xa2 },
    purple_pink = { 0xbc, 0x75, 0x9c },
    coral = { 0xeb, 0x8c, 0x78 },
    orange = { 0xff, 0x9c, 0x4e },
    amber = { 0xff, 0xc4, 0x5b },
    bright_yellow = { 0xff, 0xe9, 0x90 },
    midday = { 0xff, 0xf8, 0xc8 },
    after_noon = { 0xff, 0xed, 0x9a },
    sunset_amber = { 0xff, 0xc3, 0x61 },
    sunset_orange = { 0xff, 0xa4, 0x5d },
    sunset_coral = { 0xee, 0x82, 0x6e },
    night_end = { 0x25, 0x3b, 0x5a },
}

-- All V3 colors are in the fill; curve outline is neutral silver.
-- Stops follow actual day length instead of HTML's example 06:30/16:55.
function M.stops(sunrise, sunset)
    if not M.valid_times(sunrise, sunset) then return {} end
    local noon = (sunrise + sunset) / 2
    local hour = 1 / 24
    local source = {
        { 0, PALETTE.night_start },
        { sunrise - 1.5 * hour, PALETTE.deep_blue },
        { sunrise - .65 * hour, PALETTE.indigo },
        { sunrise - .22 * hour, PALETTE.purple_pink },
        { sunrise, PALETTE.coral },
        { sunrise + .5 * hour, PALETTE.orange },
        { sunrise + 1.2 * hour, PALETTE.amber },
        { noon - 1.6 * hour, PALETTE.bright_yellow },
        { noon, PALETTE.midday },
        { noon + 1.6 * hour, PALETTE.after_noon },
        { sunset - 1.2 * hour, PALETTE.sunset_amber },
        { sunset - .5 * hour, PALETTE.sunset_orange },
        { sunset, PALETTE.sunset_coral },
        { sunset + .5 * hour, PALETTE.purple_pink },
        { sunset + 1.25 * hour, PALETTE.violet },
        { sunset + 2.5 * hour, PALETTE.deep_blue },
        { 1, PALETTE.night_end },
    }
    -- Skip out-of-day anchors instead of collapsing them into hard borders.
    local stops = {}
    for _, item in ipairs(source) do
        if item[1] >= 0 and item[1] <= 1 then
            local c = item[2]
            stops[#stops + 1] = { at = item[1], r = c[1] / 255,
                g = c[2] / 255, b = c[3] / 255 }
        end
    end
    table.sort(stops, function(a, b) return a.at < b.at end)
    return stops
end

return M
