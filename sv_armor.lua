-- Броня из аддонов (энтити из Q-меню): по E идёт в инвентарь, а не надевается сама
if (CLIENT) then return end

local M = ix.mrp

local function itemFor(class)
    local function has(word) return class:find(word, 1, true) != nil end

    if (has("helm") or has("ssh68") or has("kaska") or has("6b47")) then return "mrp_ssh68" end

    for _, id in ipairs({"6b13", "6b3", "6b4", "6b5"}) do
        if (has(id)) then return "mrp_" .. id end
    end

    if (has("vest") or has("armor") or has("kevlar")) then return "mrp_6b13" end
end

hook.Add("PlayerUse", "mrpArmorPickup", function(client, entity)
    if (!IsValid(entity) or !entity:IsScripted() or entity:IsWeapon()) then return end

    local class = string.lower(entity:GetClass())
    if (class:sub(1, 3) == "ix_") then return end

    local id = itemFor(class)
    local character = client:GetCharacter()
    if (!id or !character or !character:GetInventory()) then return end
    if (entity.mrpTaken or (client.mrpNextArmor or 0) > CurTime()) then return false end
    client.mrpNextArmor = CurTime() + 0.5

    local inventory = character:GetInventory()
    local item = ix.item.list[id]
    if (inventory:Add(id, 1, {model = entity:GetModel()}) == false) then
        client:Notify("Нет места в инвентаре")
    else
        entity.mrpTaken = true
        entity:Remove()
        client:Notify(item.name .. " в инвентаре. Откройте TAB, чтобы надеть.")
    end

    return false
end)
