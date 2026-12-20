if (SERVER) then return end

-- Выбор оружия в стиле Helix (колёсико мыши, клавиши 1-5, ЛКМ подтверждает выбор колёсиком).
-- Классический список GMod скрывается; стандартный wepselect Helix, если он есть, отключается, чтобы не было двух списков.
local PLUGIN = PLUGIN
local M = ix.mrp

local ORDER = {"primary", "heavy", "secondary", "melee", "grenade", "medkit"}
local state = {index = 1, delta = 1, alpha = 0, alphaDelta = 0, fade = 0}

local function createWeaponHudFonts()
    local s = math.Clamp(ScrH() / 1080, 0.8, 1.3)
    surface.CreateFont("mrpWepSelect", {font = "Roboto", size = math.max(12, math.floor(14 * s + 0.5)), weight = 700, extended = true, antialias = true})
    surface.CreateFont("mrpWepSelectSmall", {font = "Roboto", size = math.max(9, math.floor(10 * s + 0.5)), weight = 600, extended = true, antialias = true})
end

createWeaponHudFonts()
hook.Add("OnScreenSizeChanged", "mrpWepSelectFonts", createWeaponHudFonts)

local WEP_BG = Color(9, 13, 12, 225)
local WEP_ROW = Color(16, 20, 18, 235)
local WEP_TEXT = Color(231, 234, 224)
local WEP_MUTED = Color(151, 160, 151)
local WEP_ACCENT = Color(205, 174, 111)
local WEP_EDGE = Color(255, 255, 255, 28)

local function fitWeaponText(text, font, maxWidth)
    text = tostring(text or "")
    surface.SetFont(font)
    if (surface.GetTextSize(text) <= maxWidth) then return text end

    local suffix = "…"
    local length = utf8.len(text) or #text
    while (length > 0) do
        length = length - 1
        text = utf8.sub(text, 1, length)
        if (surface.GetTextSize(text .. suffix) <= maxWidth) then return text .. suffix end
    end

    return suffix
end

hook.Add("InitializedPlugins", "mrpDisableWepselect", function()
    local other = ix.plugin.list and ix.plugin.list.wepselect

    if (!other) then return end

    -- Helix кэширует хуки плагинов: обнулить поле мало, надо убрать и из кэша
    for _, name in ipairs({"HUDPaint", "PlayerBindPress", "Think", "ScoreboardShow"}) do
        other[name] = nil
        if (HOOKS_CACHE and HOOKS_CACHE[name]) then HOOKS_CACHE[name][other] = nil end
    end
end)

function PLUGIN:HUDShouldDraw(name)
    if (name == "CHudWeaponSelection") then return false end
end

-- всё, между чем можно переключаться: руки, рация, надетое оружие, остальное (физган, ключи и т.п.)
local function entries()
    local client, list, used = LocalPlayer(), {}, {}
    local inventory = client:GetCharacter() and client:GetCharacter():GetInventory()
    local equipped = inventory and M.Equipped(inventory) or {}

    local function add(class, name, slot)
        if (!used[class] and client:HasWeapon(class)) then
            used[class] = true
            list[#list + 1] = {class = class, name = name, slot = slot}
        end
    end

    add("ix_hands", "Руки")
    add("ix_keys", "Ключи")
    add("mrp_radio", "Рация")

    for _, id in ipairs(ORDER) do
        local item = equipped[id]
        if (item and item.class) then add(item.class, item.name, id) end
    end

    for _, weapon in ipairs(client:GetWeapons()) do
        add(weapon:GetClass(), language.GetPhrase(weapon:GetPrintName()))
    end

    return list
end

local function show()
    state.alpha = 1
    state.fade = CurTime() + 4
    LocalPlayer():EmitSound("common/talk.wav", 50, 180)
end

local function confirm(entry)
    net.Start("mrpDraw")
        net.WriteString(entry.class)
    net.SendToServer()
end

function PLUGIN:PlayerBindPress(client, bind, pressed)
    bind = bind:lower()

    if (!pressed or !client:GetCharacter() or !client:Alive() or client:InVehicle()) then return end
    if (!bind:find("invprev") and !bind:find("invnext") and !bind:find("slot") and !bind:find("attack")) then return end

    local list = entries()

    if (bind:find("slot")) then
        -- сам выбор делает PlayerButtonDown (отправка на сервер), здесь только список и запрет стандартного переключения
        local number = tonumber(bind:match("slot(%d)"))
        if (number == 0) then number = 10 end

        for i, entry in ipairs(list) do
            if (number and entry.slot and table.KeyFromValue(M.hotkeys, entry.slot) == number) then
                state.index = i
                show()
                break
            end
        end

        return true
    elseif (bind:find("invprev") or bind:find("invnext")) then
        if (#list == 0) then return true end

        -- физган с зажатой ЛКМ: колесо меняет дистанцию
        local active = client:GetActiveWeapon()
        if (IsValid(active) and active:GetClass() == "weapon_physgun" and client:KeyDown(IN_ATTACK)) then return end

        -- список открывается с того, что сейчас в руках
        if (state.alpha == 0) then
            for i, entry in ipairs(list) do
                if (IsValid(active) and entry.class == active:GetClass()) then state.index = i break end
            end
        end

        state.index = (state.index - 1 + (bind:find("invprev") and 1 or -1)) % #list + 1
        show()

        return true
    elseif (bind:find("attack") and state.alpha > 0 and !bind:find("attack2")) then
        local entry = list[state.index]

        if (entry) then
            LocalPlayer():EmitSound("HL2Player.Use")
            confirm(entry)
            state.alpha = 0
        end

        return true
    end
end

hook.Add("HUDPaint", "mrpWepSelect", function()
    local client = LocalPlayer()
    if (!IsValid(client) or !client:Alive() or !client:GetCharacter()) then state.alpha = 0 return end

    local frameTime = FrameTime()
    state.alphaDelta = Lerp(frameTime * 10, state.alphaDelta, state.alpha)
    local fraction = state.alphaDelta
    if (fraction <= 0.01) then return end

    local list = entries()
    if (#list == 0) then state.alpha = 0 return end

    state.index = math.Clamp(state.index, 1, #list)
    state.delta = Lerp(frameTime * 12, state.delta, state.index)

    local s = math.Clamp(ScrH() / 1080, 0.8, 1.3)
    local rowH = math.floor(28 * s)
    local headerH = math.floor(30 * s)
    local firstIndex = math.max(1, state.index - 2)
    local lastIndex = math.min(#list, state.index + 2)
    local count = lastIndex - firstIndex + 1
    local pad = math.floor(8 * s)
    local panelW = math.min(320 * s, math.max(178 * s, ScrW() * 0.28))
    local panelH = headerH + count * rowH + pad * 2
    local x = math.min(ScrW() - panelW - 18 * s, ScrW() * 0.70)
    local y = math.Clamp(ScrH() * 0.5 - panelH * 0.5, 18 * s, ScrH() - panelH - 18 * s)

    local side = M.sides[M.Side(client)]
    local faction = side and side.color or WEP_ACCENT
    local alpha = 255 * fraction

    -- Компактный список справа от прицела: сам центр экрана остаётся свободным.
    surface.SetDrawColor(WEP_BG.r, WEP_BG.g, WEP_BG.b, WEP_BG.a * fraction)
    surface.DrawRect(x, y, panelW, panelH)
    surface.SetDrawColor(255, 255, 255, WEP_EDGE.a * fraction)
    surface.DrawOutlinedRect(x, y, panelW, panelH, 1)
    surface.SetDrawColor(faction.r, faction.g, faction.b, alpha)
    surface.DrawRect(x, y, math.max(2, math.floor(3 * s)), panelH)

    draw.SimpleText("ВЫБОР СНАРЯЖЕНИЯ", "mrpWepSelectSmall",
        x + pad + 3 * s, y + headerH * 0.5, Color(WEP_MUTED.r, WEP_MUTED.g, WEP_MUTED.b, alpha),
        TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    draw.SimpleText(string.format("%02d / %02d", state.index, #list), "mrpWepSelectSmall",
        x + panelW - pad, y + headerH * 0.5, Color(WEP_ACCENT.r, WEP_ACCENT.g, WEP_ACCENT.b, alpha),
        TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)

    surface.SetDrawColor(255, 255, 255, WEP_EDGE.a * fraction)
    surface.DrawRect(x + pad, y + headerH, panelW - pad * 2, 1)

    for i = firstIndex, lastIndex do
        local entry = list[i]
        local row = i - firstIndex
        local ry = y + headerH + pad + row * rowH
        local selected = i == state.index
        local key = entry.slot and table.KeyFromValue(M.hotkeys, entry.slot)
        local label = ((key and (key % 10 .. "   ") or "") .. tostring(entry.name or ""))
        label = fitWeaponText(label:utf8upper(), "mrpWepSelect", panelW - pad * 3 - 10 * s)

        if (selected) then
            surface.SetDrawColor(WEP_ROW.r, WEP_ROW.g, WEP_ROW.b, WEP_ROW.a * fraction)
            surface.DrawRect(x + pad, ry, panelW - pad * 2, rowH)
            surface.SetDrawColor(WEP_ACCENT.r, WEP_ACCENT.g, WEP_ACCENT.b, alpha)
            surface.DrawRect(x + pad, ry, math.max(2, math.floor(2 * s)), rowH)
        end

        local textColor = selected and WEP_TEXT or WEP_MUTED
        draw.SimpleText(label, "mrpWepSelect", x + pad + 7 * s, ry + rowH * 0.5,
            Color(textColor.r, textColor.g, textColor.b, alpha), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    if (state.fade < CurTime() and state.alpha > 0) then state.alpha = 0 end
end)
