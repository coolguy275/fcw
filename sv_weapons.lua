if (CLIENT) then return end

local PLUGIN = PLUGIN
local M = ix.mrp

util.AddNetworkString("mrpDraw")

-- класс оружия -> uniqueID предмета
local function itemFor(class)
    for id, item in pairs(ix.item.list) do
        if (item.isWeapon and item.class == class) then return id end
    end
end

-- ===== Оружие с земли не берётся касанием =====
-- Helix пускает лежащее оружие прямо в руки по E. Разрешена только выдача скриптом (Give).
hook.Add("PlayerCanPickupWeapon", "mrpNoTouchPickup", function(client, weapon)
    if (!client.ixWeaponGive and itemFor(weapon:GetClass())
        and CurTime() - weapon:GetCreationTime() > engine.TickInterval() * 0.5) then
        return false
    end
end)

-- запасной путь для оружия, уже лежащего на карте: E кладёт его в инвентарь
hook.Add("KeyPress", "mrpWeaponUse", function(client, key)
    local character = client:GetCharacter()
    if (key != IN_USE or !client:Alive() or !character) then return end

    local entity = client:GetEyeTrace().Entity
    if (!IsValid(entity) or !entity:IsWeapon() or IsValid(entity:GetOwner()) or entity.mrpTaken) then return end
    if (entity:GetPos():DistToSqr(client:GetShootPos()) > (M.useDistance + 40) ^ 2) then return end

    local id = itemFor(entity:GetClass())
    if (!id) then return end

    local added, reason = character:GetInventory():Add(id, 1, {ammo = math.max(entity:Clip1(), 0)})

    if (added == false) then
        client:Notify("Не помещается: " .. tostring(reason))
    else
        entity.mrpTaken = true
        entity:Remove()
    end
end)

-- Заспавненное в мире оружие превращается в предмет: зажать E -> инвентарь -> перетащить в слот.
hook.Add("OnEntityCreated", "mrpWeaponToItem", function(entity)
    if (!entity:IsWeapon()) then return end

    timer.Simple(0, function()
        if (!IsValid(entity) or IsValid(entity:GetOwner())) then return end

        local id = itemFor(entity:GetClass())
        if (!id) then return end

        local position, angles = entity:GetPos(), entity:GetAngles()
        entity:Remove()
        ix.item.Spawn(id, position + Vector(0, 0, 4), nil, angles)
    end)
end)

-- «Взять» из Q-меню: оружие кладётся в инвентарь (только админам, как и раньше)
hook.Add("PlayerGiveSWEP", "mrpGiveToInventory", function(client, class)
    local id = itemFor(class)
    local character = client:GetCharacter()
    if (!id or !character or !client:IsAdmin()) then return end

    local added, reason = character:GetInventory():Add(id)
    client:Notify(added == false and ("Не помещается: " .. tostring(reason)) or "Добавлено в инвентарь")

    return false
end)

-- ===== Рация в руках, пока она есть в инвентаре =====
timer.Create("mrpRadioSync", 1, 0, function()
    for _, client in ipairs(player.GetAll()) do
        local character = client:GetCharacter()
        local inventory = character and character:GetInventory()

        if (inventory and client:Alive()) then
            local has = inventory:HasItem("mrp_radio") and true or false

            if (has and !client:HasWeapon("mrp_radio")) then
                client:Give("mrp_radio")
            elseif (!has and client:HasWeapon("mrp_radio")) then
                client:StripWeapon("mrp_radio")
            end
        end
    end
end)

-- выбор колёсиком
net.Receive("mrpDraw", function(_, client)
    local class = net.ReadString()
    if (!client:GetCharacter() or !client:Alive()) then return end
    if ((class == "ix_hands" or class == "ix_keys") and !client:HasWeapon(class)) then client:Give(class) end
    if (!client:HasWeapon(class)) then return end

    M.DrawWeapon(client, class)
end)
