if (SERVER) then return end

-- Компактный временный список выбора оружия (колёсико мыши, клавиши 1-5, ЛКМ подтверждает выбор).
-- Классический список GMod скрывается; стандартный wepselect Helix, если он есть, отключается, чтобы не было двух списков.
local PLUGIN = PLUGIN
local M = ix.mrp
local HUD_FONT_FAMILY = "Roboto"

local ORDER = {"primary", "heavy", "secondary", "melee", "grenade", "medkit"}
local state = {index = 1, alpha = 0, alphaDelta = 0, fade = 0}

-- Русские названия для стандартного оружия GMod; классы остаются исходными.
local DEFAULT_WEAPON_NAMES = {
    weapon_physgun = "ФИЗИЧЕСКАЯ ПУШКА",
    weapon_physcannon = "ГРАВИТАЦИОННАЯ ПУШКА",
    weapon_crowbar = "МОНТИРОВКА",
    weapon_pistol = "ПИСТОЛЕТ",
    ["weapon_357"] = "РЕВОЛЬВЕР",
    weapon_smg1 = "ПИСТОЛЕТ-ПУЛЕМЁТ",
    weapon_ar2 = "ИМПУЛЬСНАЯ ВИНТОВКА",
    weapon_shotgun = "ДРОБОВИК",
    weapon_crossbow = "АРБАЛЕТ",
    weapon_frag = "ОСКОЛОЧНАЯ ГРАНАТА",
    weapon_rpg = "РЕАКТИВНЫЙ ГРАНАТОМЁТ",
    weapon_stunstick = "ЭЛЕКТРОДУБИНКА",
    weapon_bugbait = "ПРИМАНКА",
    weapon_slam = "ЗАРЯД СЛЭМ"
}

local function createWeaponHudFonts()
    local s = math.Clamp(ScrH() / 768, 0.8, 1.35)
    surface.CreateFont("mrpWepSelect", {font = HUD_FONT_FAMILY, size = math.max(11, math.floor(13 * s + 0.5)), weight = 500, extended = true, antialias = true})
end

createWeaponHudFonts()
hook.Add("OnScreenSizeChanged", "mrpWepSelectFonts", createWeaponHudFonts)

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
        local class = weapon:GetClass()
        local name = DEFAULT_WEAPON_NAMES[class] or language.GetPhrase(weapon:GetPrintName())
        add(class, name)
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

    local s = math.Clamp(ScrH() / 768, 0.8, 1.35)
    local rowH = math.floor(25 * s)
    local firstIndex = math.max(1, state.index - 2)
    local lastIndex = math.min(#list, state.index + 2)
    local count = lastIndex - firstIndex + 1
    local pad = math.floor(5 * s)
    local panelW = math.min(250 * s, math.max(180 * s, ScrW() * 0.22))
    local panelH = count * rowH + pad * 2
    local margin = math.floor(ScrW() * 0.026)
    local x = ScrW() - panelW - margin
    local y = ScrH() - panelH - math.floor(83 * s)
    local alpha = 255 * fraction

    -- The selector uses the same low-profile treatment as the HUD and stays above the ammo block.
    surface.SetDrawColor(10, 12, 12, 120 * fraction)
    surface.DrawRect(x, y, panelW, panelH)
    surface.SetDrawColor(255, 255, 255, 30 * fraction)
    surface.DrawOutlinedRect(x, y, panelW, panelH, 1)

    for i = firstIndex, lastIndex do
        local entry = list[i]
        local row = i - firstIndex
        local ry = y + pad + row * rowH
        local selected = i == state.index
        local key = entry.slot and table.KeyFromValue(M.hotkeys, entry.slot)
        local keyText = key and (tostring(key % 10) .. "  ") or ""
        local rawLabel = (keyText .. tostring(entry.name or "")):utf8upper()
        local label = fitWeaponText(rawLabel, "mrpWepSelect", panelW - pad * 2 - 8 * s)

        if (selected) then
            surface.SetDrawColor(255, 255, 255, 22 * fraction)
            surface.DrawRect(x + pad, ry, panelW - pad * 2, rowH)
            surface.SetDrawColor(83, 171, 101, alpha)
            surface.DrawRect(x + pad, ry, math.max(2, math.floor(2 * s)), rowH)
        end

        local textColor = selected and Color(239, 239, 231) or Color(168, 171, 163)
        draw.SimpleText(label, "mrpWepSelect",
            x + pad + 7 * s, ry + rowH * 0.5,
            Color(textColor.r, textColor.g, textColor.b, alpha),
            TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    if (state.fade < CurTime() and state.alpha > 0) then state.alpha = 0 end
end)
