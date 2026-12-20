-- Для каждого оружия из аддонов, у которого нет своего файла в items/weapons, предмет создаётся сам.
-- Чтобы задать название, размер или слот вручную, добавьте обычный файл предмета с тем же ITEM.class.
local M = ix.mrp

local SKIP = {ix_hands = true, ix_keys = true, mrp_radio = true, weapon_physgun = true,
    weapon_physcannon = true, gmod_tool = true, gmod_camera = true}

local SMG = {"smg", "mp5", "mp7", "mac10", "uzi", "p90", "ump", "pp19", "pp2000", "ppsh", "bizon", "kedr"}

-- тип размера из sh_sizes.lua
local function sizeKind(class, slot)
    local name = class:lower()

    if (name:find("rpg") or name:find("rpo") or name:find("launcher")) then return "rpg" end
    if (name:find("cuff")) then return "cuffs" end

    if (slot == "medkit") then return "med" end

    if (slot == "primary") then
        for _, word in ipairs(SMG) do
            if (name:find(word, 1, true)) then return "smg" end
        end
    end

    return slot
end

-- аптечки и бинты из аддонов идут в свой слот, а не в оружейные
local MEDICAL = {"medkit", "med_kit", "firstaid", "first_aid", "bandage", "ifak", "afak"}

local function isMedical(class, data)
    local name = class:lower()
    local title = tostring(data.PrintName or "")

    for _, word in ipairs(MEDICAL) do
        if (name:find(word, 1, true)) then return true end
    end

    return title:find("птечк", 1, true) != nil
end

local function category(class, data)
    local name = class:lower()

    if (isMedical(class, data)) then return "medkit" end

    if (name:find("rpg") or name:find("rpo") or name:find("launcher")) then return "heavy" end
    if (name:find("knife") or name:find("melee")) then return "melee" end
    if (name:find("grenade") or name:find("frag") or name:find("rgd") or name:find("f1_")) then return "grenade" end
    if (data.Slot == 1 or name:find("pistol")) then return "sidearm" end
    if (data.Slot == 4) then return "heavy" end

    return "primary"
end

local function register()
    local taken = {}

    for _, item in pairs(ix.item.list) do
        if (item.isWeapon) then taken[item.class] = true end
    end

    local list = {
        {ClassName = "weapon_357", PrintName = "Револьвер", Slot = 1, WorldModel = "models/weapons/w_357.mdl"},
        {ClassName = "weapon_shotgun", PrintName = "Дробовик", Slot = 3, WorldModel = "models/weapons/w_shotgun.mdl"}
    }

    for _, data in ipairs(weapons.GetList()) do
        local stored = weapons.Get(data.ClassName)
        if (stored and stored.Spawnable) then list[#list + 1] = stored end
    end

    local count = 0

    for _, data in ipairs(list) do
        local class = data.ClassName

        if (!taken[class] and !SKIP[class]) then
            local id = "mrpw_" .. class:lower()
            local ITEM = ix.item.Register(id, "base_weapons", false, nil, true)
            local slot = category(class, data)

            ITEM.name = data.PrintName or class
            ITEM.description = ITEM.name
            ITEM.category = "Оружие"
            ITEM.class = class
            ITEM.weaponCategory = slot
            ITEM.isGrenade = slot == "grenade"
            local size = M.sizes[id] or M.typeSizes[sizeKind(class, slot)]
            ITEM.width, ITEM.height = size[1], size[2]
            ITEM.model = (data.WorldModel and data.WorldModel != "") and data.WorldModel
                or "models/weapons/w_pistol.mdl"

            taken[class] = true
            count = count + 1

            if (SERVER and M.HookWeaponItem) then M.HookWeaponItem(ITEM) end
        end
    end

    print("[MRP] создано предметов для оружия из аддонов: " .. count)
end

hook.Add("InitPostEntity", "mrpAutoWeapons", register)
hook.Add("OnReloaded", "mrpAutoWeapons", register)
