-- Внешность: варианты для выбора при создании персонажа и снятие лишних частей модели

-- Модели сторон. Первая в списке стартовая, свои дополнительные дописывайте следом.
local function range(from, to)
    local list = {}
    for i = from, to do list[#list + 1] = "models/own_history_ru_" .. i .. ".mdl" end
    return list
end

-- ВНИМАНИЕ: разбивка 1-8 -> РФ, 9-12 -> ЧРИ предположительная (известно только, что 7 - РФ, 9 - ЧРИ).
-- Если какая-то модель попала не к той стороне, перенесите её номер в другой range().
local MODELS = {
    rf = range(1, 8),
    chri = range(9, 12)
}

-- бодигруппы с такими словами в названии всегда выключены
local HIDE = {"collar", "vorot", "воротн", "helm", "shlem", "kaska", "каск", "armor", "vest", "bron",
    "headgear", "head_gear", "hat", "cap", "shapka", "шапк", "ushanka", "panama", "beret", "beanie", "hood",
    "mask", "balaclava", "glasses", "bag", "pack", "pouch", "radio", "gear", "scarf", "ssh", "bandan", "kepka",
    "furazh", "6b47", "headwear"}
-- сама форма и тело: не трогаем
local KEEP = {"body", "torso", "leg", "pants", "shirt", "jacket", "form", "uniform", "boot", "hand", "arm"}
-- а эти считаются внешностью: их меняем между вариантами, а не снимаем
local LOOK = {"head", "face", "hair", "beard", "borod", "mustache", "glov"}

-- ручная настройка, если названия не подошли (смотрите mrp_bodygroups):
-- FORCE["models/own_history_ru_9.mdl"] = {[номер группы] = номер варианта}
local FORCE = {}

local MAX_VARIANTS = 4 -- на одну модель (моделей несколько)

-- броня, рюкзак и разгрузка рисуются бодигруппами самой модели (они сидят точно по фигуре):
-- слот предмета -> название бодигруппы. Если у модели такой группы нет, рисуется модель предмета.
ix.mrp.gearGroups = {body = "armor", back = "pack", extra = "vest"}

function ix.mrp.GearOnModel(entity, slot)
    local name = ix.mrp.gearGroups[slot]
    if (!name or !IsValid(entity)) then return false end

    for _, group in ipairs(entity:GetBodyGroups()) do
        if (string.lower(group.name) == name and group.num > 1) then return true end
    end

    return false
end

-- номера скинов, которые не выдаются при создании персонажа (например, со складным воротником).
-- SKIN_BLOCK["models/own_history_ru_9.mdl"] = {3, 7}
local SKIN_BLOCK = {}

local OURS = {}

for side, list in pairs(MODELS) do
    for _, path in ipairs(list) do
        OURS[path] = side
        -- без этого Helix считает модель NPC (в пути нет "player") и она стоит в T-позе
        ix.anim.SetModelClass(path, "player")
    end
end

local function matches(name, words)
    name = string.lower(name)

    for _, word in ipairs(words) do
        if (name:find(word, 1, true)) then return true end
    end
end

local function isEmpty(mesh)
    mesh = string.lower(mesh)
    return mesh == "" or mesh:find("blank") != nil or mesh:find("empty") != nil
end

local function emptyIndex(group)
    for index = 0, group.num - 1 do
        if (isEmpty(group.submodels[index] or "")) then return index end
    end
end

-- вариант без шлема, шапки и воротника, если пустого варианта у группы нет
local function cleanIndex(group)
    for index = 0, group.num - 1 do
        if (!matches(group.submodels[index] or "", HIDE)) then return index end
    end
end

-- что делать с группой: вернуть фиксированный номер или список вариантов
local function rule(path, group)
    local forced = FORCE[path] and FORCE[path][group.id]
    if (forced) then return forced end

    if (group.num <= 1) then return 0 end

    local empty = emptyIndex(group)

    -- сначала HIDE: "headgear" содержит "head", но это головной убор
    if (matches(group.name, HIDE)) then return empty or cleanIndex(group) or 0 end
    -- всё, что не лицо и не форма, снимается, если у группы есть пустой вариант
    if (empty and !matches(group.name, LOOK) and !matches(group.name, KEEP)) then return empty end

    -- варианты лица и волос без шлемов, шапок и воротника в названии модели
    local list = {}
    for index = 0, group.num - 1 do
        if (!matches(group.submodels[index] or "", HIDE)) then list[#list + 1] = index end
    end

    if (#list == 0) then return cleanIndex(group) or 0 end
    return list
end

local CHARS = "0123456789abcdefghijklmnopqrstuvwxyz"

local function variants(path)
    local ent = CLIENT and ClientsideModel(path) or ents.Create("prop_dynamic")
    if (!IsValid(ent)) then return {path} end
    if (SERVER) then ent:SetModel(path) end

    local groups, skinCount = ent:GetBodyGroups(), math.max(ent:SkinCount(), 1)
    ent:Remove()

    local blocked, skinList = {}, {}
    for _, n in ipairs(SKIN_BLOCK[path] or {}) do blocked[n] = true end
    for n = 0, skinCount - 1 do
        if (!blocked[n]) then skinList[#skinList + 1] = n end
    end
    if (#skinList == 0) then skinList[1] = 0 end
    local skins = #skinList

    -- все сочетания лиц, волос и скинов
    local total = skins

    for _, group in ipairs(groups) do
        local result = rule(path, group)
        if (istable(result)) then total = total * #result end
    end

    local count = math.min(total, MAX_VARIANTS)
    local step = math.max(1, math.floor(total / count))

    local function gcd(a, b) while (b != 0) do a, b = b, a % b end return a end
    while (gcd(step, total) != 1) do step = step + 1 end

    local output = {}

    for i = 0, count - 1 do
        local number = (i * step) % total
        local skin = skinList[number % skins + 1]
        number = math.floor(number / skins)

        local code = {}

        for _, group in ipairs(groups) do
            local result = rule(path, group)
            local index = result

            if (istable(result)) then
                index = result[number % #result + 1]
                number = math.floor(number / #result)
            end

            code[group.id + 1] = CHARS:sub(index + 1, index + 1)
        end

        output[#output + 1] = {path, skin, table.concat(code)}
    end

    return output
end

-- список должен совпадать на сервере и клиенте: Helix передаёт только номер варианта
local function build()
    for _, faction in pairs(ix.faction.indices) do
        local list = MODELS[faction.mrpSide or ""]

        if (list) then
            local models = {}

            for _, path in ipairs(list) do
                if (util.IsValidModel(path) or file.Exists(path, "GAME")) then
                    util.PrecacheModel(path)
                    table.Add(models, variants(path))
                end
            end

            if (#models > 0) then faction.models = models end
        end
    end
end

hook.Add("InitPostEntity", "mrpSkinVariants", build)
hook.Add("OnReloaded", "mrpSkinVariants", function() timer.Simple(0, build) end)

if (CLIENT) then
    concommand.Add("mrp_bodygroups", function()
        local client = LocalPlayer()
        print(client:GetModel(), "skins: " .. client:SkinCount())
        PrintTable(client:GetBodyGroups())
        PrintTable(client:GetMaterials())
    end)


    -- обзор всех скинов модели с номерами: mrp_skinview [модель]. По нему выбирают, какие скины
    -- (куртки, бушлаты) не выдавать: SKIN_BLOCK вверху файла.
    concommand.Add("mrp_skinview", function(_, _, args)
        local path = string.lower(args[1] or LocalPlayer():GetModel())
        if (!util.IsValidModel(path)) then print("Нет такой модели: " .. path) return end

        local probe = ClientsideModel(path)
        if (!IsValid(probe)) then return end
        local count, groups = math.max(probe:SkinCount(), 1), probe:GetBodyGroups()
        probe:Remove()

        local frame = vgui.Create("DFrame")
        frame:SetSize(math.min(ScrW() - 40, 1500), math.min(ScrH() - 40, 900))
        frame:Center()
        frame:SetTitle("Скины: " .. path)
        frame:MakePopup()

        local scroll = frame:Add("DScrollPanel")
        scroll:Dock(FILL)
        local grid = scroll:Add("DIconLayout")
        grid:Dock(TOP)
        grid:SetSpaceX(6)
        grid:SetSpaceY(6)

        for skin = 0, count - 1 do
            local cell = grid:Add("DPanel")
            cell:SetSize(170, 330)

            local view = cell:Add("DModelPanel")
            view:Dock(FILL)
            view:SetModel(path)
            view:SetFOV(30)
            view:SetLookAt(Vector(0, 0, 36))
            view:SetCamPos(Vector(110, 0, 40))
            view.LayoutEntity = function() end
            view.Entity:SetSkin(skin)

            for _, group in ipairs(groups) do
                local result = rule(path, group)
                view.Entity:SetBodygroup(group.id, istable(result) and 0 or result)
            end

            local title = cell:Add("DLabel")
            title:Dock(TOP)
            title:SetText("Скин " .. skin)
            title:SetTextColor(color_black)
            title:SetContentAlignment(5)
        end
    end)

    -- какие ещё модели формы установлены: их можно дописать в MODELS
    concommand.Add("mrp_models", function()
        for _, f in ipairs(file.Find("models/own_history*.mdl", "GAME")) do print("models/" .. f) end
    end)

    return
end

local function apply(client)
    if (!IsValid(client)) then return end

    local path = string.lower(client:GetModel())
    local character = client:GetCharacter()
    if (!OURS[path] or !character) then return end

    -- выбранная внешность своей стороны (смена модели сбрасывает её)
    if (OURS[path] == ix.mrp.Faction(character).mrpSide) then
        client:SetSkin(character:GetData("skin", 0))

        for id, value in pairs(character:GetData("groups", {})) do
            client:SetBodygroup(tonumber(id), value)
        end
    end

    for _, group in ipairs(client:GetBodyGroups()) do
        local result = rule(path, group)
        if (!istable(result)) then client:SetBodygroup(group.id, result) end
    end

    -- надетое показывается бодигруппой модели
    local inventory = character:GetInventory()
    local equipped = inventory and ix.mrp.Equipped(inventory) or {}

    for slot, name in pairs(ix.mrp.gearGroups) do
        for _, group in ipairs(client:GetBodyGroups()) do
            if (string.lower(group.name) == name and group.num > 1) then
                client:SetBodygroup(group.id, equipped[slot] and 1 or 0)
            end
        end
    end
end

ix.mrp.ApplyLook = apply

local function later(client)
    timer.Simple(0.2, function() apply(client) end)
end

hook.Add("PlayerModelChanged", "mrpSkins", later)
hook.Add("PostPlayerLoadout", "mrpSkins", later)

-- форма своей стороны не должна заменять выбранную при создании модель
function ix.mrp.SameSideModel(current, target)
    local side = OURS[string.lower(current)]
    return side != nil and side == OURS[string.lower(target)]
end
