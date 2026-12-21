if (SERVER) then return end

-- Выбор оружия в стиле Helix (колёсико мыши, клавиши 1-5, ЛКМ подтверждает выбор колёсиком).
-- Классический список GMod скрывается; стандартный wepselect Helix, если он есть, отключается, чтобы не было двух списков.
local PLUGIN = PLUGIN
local M = ix.mrp

local ORDER = {"primary", "heavy", "secondary", "melee", "grenade", "medkit"}

-- Русские названия стандартного оружия GMod сохранены отдельно от визуального редизайна.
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

local state = {index = 1, delta = 1, alpha = 0, alphaDelta = 0, fade = 0}
local matrixScale = Vector(1, 1, 0)

surface.CreateFont("mrpWepSelect", {font = "Roboto", size = math.max(26, ScreenScale(14)), weight = 1000, extended = true})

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
    state.delta = Lerp(frameTime * 12, state.delta, state.index)

    local x, y = ScrW() * 0.5, ScrH() * 0.5
    local spacing = math.pi * 0.85
    local radius = 240 * fraction
    local shiftX = ScrW() * 0.02
    local accent = ix.config.Get("color")

    surface.SetFont("mrpWepSelect")

    for i, entry in ipairs(list) do
        local theta = (i - state.delta) * 0.1
        local color = ColorAlpha(i == state.index and accent or color_white, (255 - math.abs(theta * 3) * 255) * fraction)
        local number = entry.slot and table.KeyFromValue(M.hotkeys, entry.slot)
        local name = ((number and (number % 10 .. "  ") or "") .. entry.name):utf8upper()
        local _, ty = surface.GetTextSize(name)
        local scale = 1 - math.abs(theta * 2)

        local matrix = Matrix()
        matrix:Translate(Vector(
            shiftX + x + math.cos(theta * spacing + math.pi) * radius + radius,
            y + math.sin(theta * spacing + math.pi) * radius - ty / 2, 1))
        matrix:Scale(matrixScale * scale)

        cam.PushModelMatrix(matrix)
            ix.util.DrawText(name, 2, ty / 2, color, 0, 1, "mrpWepSelect")
        cam.PopModelMatrix()
    end

    if (state.fade < CurTime() and state.alpha > 0) then state.alpha = 0 end
end)
