# magic-trackpad-hyprland

A ready-made macOS-like Apple Magic Trackpad setup for Arch Linux + Hyprland:
pointer acceleration, scrolling, clicks and the 3-finger workspace swipe in one file.

The pointer curve is not tuned by feel: it is rebuilt from the coefficients macOS
itself uses (`IOHIDParametricAcceleration`, acceleration index 1.0, read with
`hidutil dump services` on a Mac) and fed to libinput as a `custom` acceleration
profile. The goal is that the trackpad feels the same after moving it from the
Mac to the Linux box.

Tested with Hyprland 0.57.2 (Lua config), libinput 1.32.0, kernel driver
`hid-magicmouse`, Magic Trackpad over Bluetooth (`004C:0324`).

## Config

[`magic-trackpad.lua`](magic-trackpad.lua):

```lua
hl.config({
    input = {
        -- Touchpad-only settings (do not affect mice; apply over both BT and USB-C).
        touchpad = {
            natural_scroll          = true,  -- macOS-like scroll direction (touchpad only)
            scroll_factor           = 0.5,   -- tame Magic Trackpad's fast Linux two-finger scroll
            clickfinger_behavior    = true,  -- physical press: 1f=LMB, 2f=RMB, 3f=MMB (macOS-style)
            tap_to_click            = true,  -- Hyprland default: true
            tap_and_drag            = true,  -- Hyprland default: true
            drag_lock               = 0,     -- Hyprland default: 0 (off)
            drag_3fg                = 0,     -- Hyprland default: 0 (off; 3-finger swipe switches workspaces)
            disable_while_typing    = false, -- external desktop trackpad: don't pause on key presses / modifiers
            middle_button_emulation = false, -- Hyprland default: false (3-finger clickfinger handles MMB)
        },

        -- Must stay false so the per-device custom `accel_profile` works on the Magic Trackpad.
        force_no_accel = false,
    },

    -- Short, macOS-like 3-finger workspace swipe.
    gestures = {
        workspace_swipe_distance           = 120,  -- default: 300
        workspace_swipe_cancel_ratio       = 0.25, -- default: 0.5
        workspace_swipe_min_speed_to_force = 15,   -- default: 30
        workspace_swipe_invert             = true, -- default: true
        workspace_swipe_direction_lock     = true, -- default: true
    },
})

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

hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
```

## Install

1. Pair the trackpad (`bluez`, `bluez-utils`):

   ```sh
   bluetoothctl scan on            # wait for "Magic Trackpad", note its MAC
   bluetoothctl pair    <MAC>
   bluetoothctl trust   <MAC>
   bluetoothctl connect <MAC>
   ```

2. Check the device name Hyprland sees; edit the names in the file if yours differ:

   ```sh
   hyprctl devices | grep -i trackpad
   ```

3. Copy the file and load it at the end of `hyprland.lua` (or just paste its
   contents there). It only sets the keys listed above; the rest of your
   `input` section is left alone.

   ```sh
   cp magic-trackpad.lua ~/.config/hypr/
   ```

   ```lua
   dofile(os.getenv("HOME") .. "/.config/hypr/magic-trackpad.lua")
   ```

4. Set `display_ratio` for your setup (see below), then:

   ```sh
   Hyprland --verify-config && hyprctl reload
   ```

## Adapting

- `display_ratio` — logical width under Hyprland divided by logical width under
  macOS on the same monitor. Mine is a 4K display at Hyprland scale 1.25
  (3840 / 1.25 = 3072) versus macOS "looks like 3008". Use `1` if both match.
- `a`, `b`, `c`, `t` — the macOS curve for acceleration index 1.0. For another
  tracking speed take the matching entry from `hidutil dump services` on the Mac.
- `interval_ms` — median report interval measured over Bluetooth on my machine.

## Known limits

- Matches macOS up to about 740 mm/s finger speed. Faster flicks continue along
  the tangent instead of Apple's square-root roll-off, so they travel a bit further.
- Plugging the trackpad into a Mac with a cable re-pairs it to that Mac. Afterwards
  Linux shows it as connected but it does not work; fix with
  `bluetoothctl remove <MAC>` and pair again.
