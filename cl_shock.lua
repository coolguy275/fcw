if (SERVER) then return end

local shock, dsp, nextRing = 0, false, 0
local left, right = Material("vgui/gradient-l"), Material("vgui/gradient-r")
local up, down = Material("vgui/gradient-u"), Material("vgui/gradient-d")

-- звон в ушах создаётся кодом, звуковые файлы не нужны
sound.Generate("mrp_ringing", 22050, 4, function(sample)
    local t = sample / 22050
    local fade = math.min(1, t * 20) * math.max(0, 1 - t / 4)
    return math.sin(t * 2 * math.pi * 4300) * fade * 0.25
end)

net.Receive("mrpShock", function()
    local power, blast = net.ReadFloat(), net.ReadBool()

    if (blast) then
        shock = math.max(shock, power)
    else
        -- одна стрельба даёт только лёгкую контузию
        shock = math.max(shock, math.min(0.55, shock + power))
    end

    if (shock >= 0.45 and nextRing < CurTime()) then
        nextRing = CurTime() + 4
        surface.PlaySound("mrp_ringing")

        if (blast) then
            LocalPlayer():SetDSP(35)
            dsp = true
        end
    end
end)

hook.Add("Think", "mrpShock", function()
    local client = LocalPlayer()
    if (!IsValid(client)) then return end

    shock = client:Alive() and math.max(0, shock - FrameTime() * 0.18) or 0

    if (dsp and shock < 0.25) then
        client:SetDSP(0)
        dsp = false
    end
end)

hook.Add("RenderScreenspaceEffects", "mrpShock", function()
    if (shock <= 0.01) then return end

    DrawColorModify({
        ["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0,
        ["$pp_colour_brightness"] = -0.12 * shock, ["$pp_colour_contrast"] = 1 - 0.1 * shock,
        ["$pp_colour_colour"] = 1 - 0.6 * shock,
        ["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0
    })
end)

-- темнота по краям экрана
hook.Add("HUDPaintBackground", "mrpShock", function()
    if (shock <= 0.01) then return end

    local w, h = ScrW(), ScrH()
    local sx, sy = w * 0.38, h * 0.42
    surface.SetDrawColor(0, 0, 0, 255 * math.min(1, shock * 1.4))

    for _, edge in ipairs({{left, 0, 0, sx, h}, {right, w - sx, 0, sx, h}, {up, 0, 0, w, sy}, {down, 0, h - sy, w, sy}}) do
        surface.SetMaterial(edge[1])
        surface.DrawTexturedRect(edge[2], edge[3], edge[4], edge[5])
    end
end)
