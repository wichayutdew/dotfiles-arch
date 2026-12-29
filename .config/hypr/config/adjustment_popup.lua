local adjustment
local symbols = { volume = "󰕾", mic = "󰍬", brightness = "󰃠" }
local muted_symbols = { volume = "󰝟", mic = "󰍭" }

function dotfiles_adjustment_popup(control, level, muted)
    local icon = muted == 1 and muted_symbols[control] or symbols[control]
    if not icon then return end
    local filled = math.floor(math.min(100, math.max(0, level)) / 5 + 0.5)
    local text = icon .. "  " .. string.rep("━", filled) .. string.rep("┄", 20 - filled)
    if adjustment and adjustment:is_alive() then
        adjustment:set_text(text)
        adjustment:set_timeout(1100)
    else
        adjustment = hl.notification.create({ text = text, timeout = 1100, icon = "none", font_size = 16 })
    end
end
