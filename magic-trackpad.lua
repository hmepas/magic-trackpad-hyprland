-- Apple Magic Trackpad (Bluetooth uses the first name; USB-C exposes both interfaces).
-- Match the pointer feel of a MacBook's built-in trackpad on the same display.
-- IOHIDParametricAcceleration, index 1.0, coefficients from `hidutil dump services`.
local function mac_trackpad_profile()
    -- One sample per Mac HID count at the measured median report interval.
    -- libinput normalizes both Magic Trackpad axes to 47 units/mm before acceleration.
    local interval_ms, cpi = 8.197, 400
    local step = 47 * 25.4 / cpi / interval_ms
    local display_ratio = 3072 / 3008 -- logical widths: Hyprland (3840 px at scale 1.25), macOS
    local a, b, c = 60293 / 65536, (75366 / 65536) ^ 2, (11796 / 65536) ^ 3
    local function polynomial(x) return x * (a + x * (b + x * c)) end
    local t = 7
    local slope = a + 2 * b * t + 3 * c * t ^ 2
    local points = { string.format("custom %.8f", step) }
    -- Apple's reference rate is 67 Hz and its cursor scale is 96/67. libinput
    -- extrapolates the last two of 64 points along the tangent, matching Apple
    -- until x=16 (~740 mm/s). Faster flicks omit the square-root roll-off.
    for i = 0, 63 do
        local x = i * 67 / cpi
        local y = x <= t and polynomial(x) or polynomial(t) + slope * (x - t)
        points[#points + 1] = string.format("%.8f", y * (96 / 67) * display_ratio / interval_ms)
    end
    return table.concat(points, " ")
end
local trackpad_accel = mac_trackpad_profile()

for _, name in ipairs({ "apple-inc.-magic-trackpad", "apple-inc.-magic-trackpad-1" }) do
    hl.device({
        name          = name,
        accel_profile = trackpad_accel,
        scroll_points = "1 0 0.2238", -- preserve adaptive two-finger scrolling
        sensitivity   = 0,
    })
end
