if (CLIENT) then return end

-- Шкаф с экипировкой: форма, броня и шлем выбираются в меню и сразу надеваются.
-- Админ ставит шкафы командой /WardrobeAdd, убирает /WardrobeRemove (сохраняются на карте).
local PLUGIN = PLUGIN
local M = ix.mrp

util.AddNetworkString("mrpWardrobeOpen")
util.AddNetworkString("mrpWardrobeTake")

-- ===== Расстановка =====
local function create(position, angles)
    local entity = ents.Create("mrp_wardrobe")
    if (!IsValid(entity)) then return end

    entity:SetPos(position)
    entity:SetAngles(angles)
    entity:Spawn()

    return entity
end

local function save()
    local list = {}

    for _, entity in ipairs(ents.FindByClass("mrp_wardrobe")) do
        list[#list + 1] = {entity:GetPos(), entity:GetAngles()}
    end

    PLUGIN:SetData(list)
end

function PLUGIN:SaveData() save() end

function PLUGIN:LoadData()
    for _, data in ipairs(self:GetData() or {}) do create(data[1], data[2]) end
end

ix.command.Add("WardrobeAdd", {
    description = "Поставить шкаф с экипировкой перед собой",
    adminOnly = true,
    OnRun = function(self, client)
        local trace = client:GetEyeTrace()
        local angles = Angle(0, client:EyeAngles().y + 180, 0)

        create(trace.HitPos + trace.HitNormal * 2, angles)
        save()

        return "Шкаф поставлен"
    end
})

ix.command.Add("WardrobeRemove", {
    description = "Убрать шкаф, на который вы смотрите",
    adminOnly = true,
    OnRun = function(self, client)
        local entity = client:GetEyeTrace().Entity

        if (!IsValid(entity) or entity:GetClass() != "mrp_wardrobe") then return "Наведитесь на шкаф" end

        entity:Remove()
        timer.Simple(0, save)

        return "Шкаф убран"
    end
})

-- ===== Выдача =====
local COLUMNS = {uniform = "uniform", armor = "body", helmet = "head"}

local function allowed(client, column, id)
    local list = M.wardrobe[column]
    list = list and (list[M.Side(client)] or list)

    return istable(list) and table.HasValue(list, id)
end

local function findOwned(inventory, id)
    for item in inventory:Iter() do
        if (item.uniqueID == id and !item:GetData("equip")) then return item end
    end
end

local function equip(client, item)
    local run = item.functions.Equip
    if (!run) then return end

    item.player = client
    if (run.OnCanRun(item) != false) then run.OnRun(item) end
    item.player = nil
end

-- предметы, только что созданные шкафом, появляются в инвентаре не сразу: ждём и надеваем
local function equipIssued(client, character, tries)
    if (!IsValid(client) or client:GetCharacter() != character) then return end

    local pending = false

    for item in character:GetInventory():Iter() do
        if (item:GetData("mrpIssued")) then
            item:SetData("mrpIssued", nil)
            equip(client, item)
            pending = true
        end
    end

    if (!pending and tries > 0) then
        timer.Simple(0.3, function() equipIssued(client, character, tries - 1) end)
    end
end

net.Receive("mrpWardrobeTake", function(_, client)
    local character = client:GetCharacter()
    local inventory = character and character:GetInventory()
    if (!inventory or !client:Alive() or (client.mrpNextTake or 0) > CurTime()) then return end

    local near = false

    for _, entity in ipairs(ents.FindInSphere(client:GetPos(), 200)) do
        if (entity:GetClass() == "mrp_wardrobe") then near = true break end
    end

    if (!near) then return end
    client.mrpNextTake = CurTime() + 2

    local issued = 0

    for _, column in ipairs({"uniform", "armor", "helmet"}) do
        local id = net.ReadString()
        local slot = COLUMNS[column]
        local current = M.Equipped(inventory)[slot]

        if (id == "none" and column != "uniform") then
            if (current) then current:Unequip(client) end
        elseif (id != "" and ix.item.list[id] and allowed(client, column, id)) then
            if (!current or current.uniqueID != id) then
                if (current) then current:Unequip(client) end

                local owned = findOwned(inventory, id)

                if (owned) then
                    equip(client, owned)
                elseif (inventory:Add(id, 1, {mrpIssued = true}) == false) then
                    client:Notify("Нет места в инвентаре: " .. ix.item.list[id].name)
                else
                    issued = issued + 1
                end
            end
        end
    end

    if (issued > 0) then equipIssued(client, character, 6) end
    client:Notify("Экипировка обновлена")
end)
