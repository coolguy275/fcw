-- Единая настройка размеров предметов в клетках: {ширина, высота}.
local M = ix.mrp

M.sizes = {
    mrp_medkit = {1, 1}, mrp_bandage = {1, 1},       -- 1 клетка
    mrp_rgd5 = {1, 1},                               -- граната: 1
    mrp_cuffs = {2, 1},                              -- наручники: 2 (когда появится такой предмет)
    mrp_pm = {3, 1},                                 -- пистолет: 3
    mrp_ak74 = {3, 2}, mrp_rpk74 = {3, 2}, mrp_svd = {3, 2}, -- автомат, пулемёт, винтовка: 6
    mrp_6b3 = {2, 4}, mrp_6b4 = {2, 4}, mrp_6b5 = {2, 4},    -- бронежилет: 8
    mrp_rpg = {5, 2}                                 -- RPG: 10
}

-- для оружия из аддонов (по типу)
M.typeSizes = {sidearm = {3, 1}, smg = {2, 2}, primary = {3, 2}, heavy = {3, 2},
    rpg = {5, 2}, med = {1, 1}, cuffs = {2, 1}, melee = {2, 1}, grenade = {1, 1}}

local function apply()
    local count = 0

    for id, size in pairs(M.sizes) do
        local item = ix.item.list[id]

        if (item) then
            item.width, item.height = size[1], size[2]
            count = count + 1
        end
    end

    print("[MRP] версия v24: размеры заданы предметам: " .. count)
end

-- предметы плагина Helix загружает раньше sh_plugin.lua, поэтому размеры можно задать сразу
apply()
hook.Add("InitializedPlugins", "mrpSizes", apply)
hook.Add("OnReloaded", "mrpSizes", apply)
