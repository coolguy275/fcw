if (CLIENT) then return end

local PLUGIN = PLUGIN
local M = ix.mrp

util.AddNetworkString("mrpHotkey")
util.AddNetworkString("mrpPickup")

function PLUGIN:OnCharacterCreated(client, character)
    -- ошибка в стартовом наборе не должна ломать создание персонажа
    local ok, err = pcall(function()
        local inventory = character:GetInventory()
        local owner = character:GetRank() .. " " .. character:GetName() .. ", " .. M.Short(character)
        local kit = M.kits[M.Faction(character).mrpSide or "rf"]

        for _, id in ipairs(kit) do
            local added, reason = inventory:Add(id, 1, id == "mrp_id" and {owner = owner} or nil)

            if (added == false) then ErrorNoHalt("[MRP] не выдан " .. id .. ": " .. tostring(reason) .. "\n") end
        end
    end)

    if (!ok) then ErrorNoHalt("[MRP] ошибка стартового набора: " .. tostring(err) .. "\n") end
end

-- в ненадетый рюкзак класть нельзя
function PLUGIN:CanTransferItem(item, current, inventory)
    if (!inventory or inventory.id == 0 or !inventory.owner) then return end

    local character = ix.char.loaded[inventory.owner]
    local main = character and character:GetInventory()
    if (!main or inventory == main) then return end

    for bag in main:Iter() do
        if (bag.isBag and bag:GetData("id") == inventory:GetID() and !bag:GetData("equip")) then
            return false
        end
    end
end

function PLUGIN:CanPlayerEquipItem(client, item)
    if (item.invID != client:GetCharacter():GetInventory():GetID()) then return false end
end

-- ===== Руки и оружие в руках =====
-- У моделей group03 нет своих рук от первого лица: без этого руки (и оружие в них) не рисуются
local ARMS = "models/weapons/c_arms_citizen.mdl"

function PLUGIN:PlayerSetHandsModel(client, entity)
    entity:SetModel(ARMS)
    entity:SetSkin(0)
    entity:SetBodyGroups("00000000")

    return true
end

-- после смены модели (форма) заново создать руки
function PLUGIN:PlayerModelChanged(client)
    timer.Simple(0, function()
        if (IsValid(client)) then client:SetupHands() end
    end)
end

-- после респавна руки и модель оружия тоже нужно пересоздать
function PLUGIN:PostPlayerLoadout(client)
    timer.Simple(0.1, function()
        if (!IsValid(client) or !client:Alive()) then return end

        if (!client:HasWeapon("ix_keys")) then client:Give("ix_keys") end

        -- вернуть запасные патроны, которые были до смерти
        if (client.mrpReserve and client.mrpReserveChar == client:GetCharacter()) then
            for id, count in pairs(client.mrpReserve) do client:SetAmmo(count, id) end
        end
        client.mrpReserve, client.mrpReserveChar = nil, nil

        client:SetupHands()
        if (client.SetWepRaised) then client:SetWepRaised(true) end
    end)
end

-- взять оружие в руки: поднять и выбрать
local function drawWeapon(client, class)
    if (!IsValid(client) or !client:Alive() or !client:HasWeapon(class)) then return end

    if (client.SetWepRaised) then client:SetWepRaised(true) end
    client:SelectWeapon(class)
end

M.DrawWeapon = drawWeapon

-- когда игрок надевает оружие из инвентаря, оно сразу оказывается в руках
function M.HookWeaponItem(item)
    item:PostHook("Equip", function(this)
        local client, class = this.player, this.class

        -- первое надевание: в оружии уже стоит магазин (иначе стрелять нечем)
        if (IsValid(client) and this:GetData("equip") and !this:GetData("mrpLoaded")) then
            this:SetData("mrpLoaded", true)

            local weapon = client:GetWeapon(class)

            if (IsValid(weapon) and !this.isGrenade) then
                local ammoType = weapon:GetPrimaryAmmoType()

                if (weapon:GetMaxClip1() > 0) then
                    if (weapon:Clip1() <= 0) then weapon:SetClip1(weapon:GetMaxClip1()) end
                elseif (ammoType >= 0 and client:GetAmmoCount(ammoType) <= 0) then
                    client:GiveAmmo(1, ammoType, true) -- РПГ: один выстрел в запасе
                end
            end
        end

        timer.Simple(0, function()
            drawWeapon(client, class)
        end)
    end)
end

function PLUGIN:InitializedPlugins()
    for _, item in pairs(ix.item.list) do
        if (item.isWeapon and item.PostHook) then M.HookWeaponItem(item) end
    end
end

function PLUGIN:OnItemTransferred(item)
    if (item:GetData("quick")) then item:SetData("quick", nil) end
end

local function hit(client, slot, damage, factor)
    local character = client:GetCharacter()
    local item = character and M.Equipped(character:GetInventory())[slot]
    if (!item or !item.protection) then return end

    local dur = item:GetData("dur", item.durability)
    if (dur <= 0) then return end

    local raw = damage:GetDamage()
    damage:ScaleDamage(1 - item.protection * (factor or 1) * (0.5 + 0.5 * dur / item.durability))
    item:SetData("dur", math.max(0, math.floor(dur - math.max(1, raw * 0.5))))
end

function PLUGIN:ScalePlayerDamage(client, group, damage)
    if (group == HITGROUP_HEAD) then
        hit(client, "head", damage)
    elseif (group == HITGROUP_CHEST or group == HITGROUP_STOMACH) then
        hit(client, "body", damage)
    end
end

function PLUGIN:EntityTakeDamage(entity, damage)
    if (entity:IsPlayer() and damage:IsExplosionDamage()) then hit(entity, "body", damage, 0.6) end
end

-- ===== Тела =====
function PLUGIN:ShouldSpawnClientRagdoll()
    return false
end

-- инвентарь, надетые вещи и патроны сохраняются после смерти
function PLUGIN:DoPlayerDeath(client)
    local character = client:GetCharacter()
    if (!character or !character:GetInventory()) then return end

    local saved = {}

    for item in character:GetInventory():Iter() do
        if (item.isWeapon and item:GetData("equip")) then
            local weapon = client:GetWeapon(item.class)
            saved[#saved + 1] = {item, math.max(IsValid(weapon) and weapon:Clip1() or item:GetData("ammo", 0), 0)}
        end
    end

    client.mrpReserve, client.mrpReserveChar = table.Copy(client:GetAmmo()), character

    -- база оружия Helix в PlayerDeath снимает оружие и обнуляет патроны: восстанавливаем сразу после неё
    timer.Simple(0, function()
        for _, data in ipairs(saved) do
            data[1]:SetData("equip", true)
            data[1]:SetData("ammo", data[2])
        end
    end)

    local ragdoll = ents.Create("prop_ragdoll")
    ragdoll:SetModel(client:GetModel())
    ragdoll:SetPos(client:GetPos())
    ragdoll:SetAngles(client:GetAngles())
    ragdoll:Spawn()
    ragdoll:SetSkin(client:GetSkin())
    for _, group in ipairs(client:GetBodyGroups()) do
        ragdoll:SetBodygroup(group.id, client:GetBodygroup(group.id))
    end
    for i = 0, #client:GetMaterials() - 1 do
        ragdoll:SetSubMaterial(i, client:GetSubMaterial(i))
    end
    ragdoll:SetCollisionGroup(COLLISION_GROUP_WEAPON)
    ragdoll:SetNetVar("mrpBody", true)
    ragdoll:SetNetVar("mrpGear", client:GetNetVar("mrpGear"))
    ragdoll:SetNetVar("mrpSide", M.Side(client))

    for i = 0, ragdoll:GetPhysicsObjectCount() - 1 do
        local physics = ragdoll:GetPhysicsObjectNum(i)
        local position, angles = client:GetBonePosition(ragdoll:TranslatePhysBoneToBone(i))

        if (IsValid(physics) and position) then
            physics:SetPos(position)
            physics:SetAngles(angles)
            physics:SetVelocity(client:GetVelocity())
        end
    end

    SafeRemoveEntityDelayed(ragdoll, M.bodyLifetime)
end

-- что надето: видно всем
timer.Create("mrpGear", 1, 0, function()
    for _, client in ipairs(player.GetAll()) do
        local character = client:GetCharacter()

        if (character and character:GetInventory()) then
            local gear = {}

            for slot, item in pairs(M.Equipped(character:GetInventory())) do
                if (item.attach) then gear[#gear + 1] = slot .. "=" .. item.uniqueID .. ":" .. (item:GetData("model") or "") .. ";" end
            end

            table.sort(gear)
            gear = table.concat(gear)

            if (client:GetNetVar("mrpGear") != gear) then
                client:SetNetVar("mrpGear", gear)
                if (M.ApplyLook) then M.ApplyLook(client) end
            end
            if (client:GetNetVar("mrpSide") != M.Side(client)) then client:SetNetVar("mrpSide", M.Side(client)) end
            if (client:GetNetVar("mrpCmd", false) != M.IsCmd(client)) then client:SetNetVar("mrpCmd", M.IsCmd(client)) end
        end
    end
end)

net.Receive("mrpHotkey", function(_, client)
    local slot = M.hotkeys[net.ReadUInt(4)]
    local character = client:GetCharacter()

    if (!slot or !character or !client:Alive() or (client.mrpNextKey or 0) > CurTime()) then return end
    client.mrpNextKey = CurTime() + 0.2

    local item = M.Equipped(character:GetInventory())[slot]
    if (!item) then return end

    if (item.isWeapon) then
        drawWeapon(client, item.class)
    else
        ix.item.PerformInventoryAction(client, "Use", item.id, item.invID, {})
    end
end)

-- подбор предмета с земли после удержания E
net.Receive("mrpPickup", function(_, client)
    local entity = net.ReadEntity()
    local character = client:GetCharacter()

    if (!character or !client:Alive() or !IsValid(entity) or entity:GetClass() != "ix_item") then return end
    if ((client.mrpNextPickup or 0) > CurTime()) then return end
    if (entity:GetPos():DistToSqr(client:GetShootPos()) > (M.useDistance + 60) ^ 2) then return end

    client.mrpNextPickup = CurTime() + 0.4

    local item = entity.GetItemTable and entity:GetItemTable()
    if (!item) then return end

    -- то же действие "take", которое вызывает стандартное удержание E в Helix
    item.player, item.entity = client, entity

    if (item.functions.take.OnCanRun(item) != false) then
        ix.item.PerformInventoryAction(client, "take", entity)
    end

    item.player, item.entity = nil, nil
end)
