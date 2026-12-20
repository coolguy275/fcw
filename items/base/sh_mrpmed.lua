ITEM.name = "Расходник"
ITEM.description = "Расходный предмет."
ITEM.category = "Медицина"
ITEM.model = "models/items/healthkit.mdl"
ITEM.useTime = 3

ITEM.functions.Use = {
    name = "Использовать", icon = "icon16/heart.png",
    OnRun = function(item)
        local client, id = item.player, item.id

        if ((client.mrpBusy or 0) > CurTime()) then return false end
        client.mrpBusy = CurTime() + item.useTime

        client:SetAction(item.name, item.useTime, function()
            local current = ix.item.instances[id]

            -- предмет мог быть передан или выброшен, пока шло действие
            if (!current or !IsValid(client) or !client:Alive() or current:GetOwner() != client) then
                if (IsValid(client)) then client:Notify("Действие прервано") end
                return
            end

            if (current:Apply(client) != false) then current:Remove() end
        end)

        return false
    end,
    OnCanRun = function(item)
        return !IsValid(item.entity) and IsValid(item.player)
    end
}

function ITEM:Apply(client)
    local character = client:GetCharacter()
    local limbs = table.Copy(character:GetData("limbs", {}))

    if (client:Health() >= client:GetMaxHealth() and !next(limbs)) then
        client:Notify("Лечение не требуется")
        return false
    end

    local bonus = ix.mrp.HasSkill(character, "medic") and 1.5 or 1

    for limb, value in pairs(limbs) do
        value = value + (self.limbHeal or 25) * bonus
        limbs[limb] = value < 100 and value or nil
    end

    character:SetData("limbs", limbs)
    ix.mrp.HealOverTime(client, (self.heal or 10) * bonus)
end

local function slot(name, id)
    return {
        name = name, icon = "icon16/key.png",
        OnRun = function(item)
            local taken = ix.mrp.Equipped(item.player:GetCharacter():GetInventory())[id]
            if (taken) then taken:SetData("quick", nil) end
            item:SetData("quick", id)
            return false
        end,
        OnCanRun = function(item)
            return !IsValid(item.entity) and item:GetData("quick") != id
        end
    }
end

-- в слот аптечки кладутся только предметы с ITEM.isMedkit
local medSlot = slot("В слот аптечки", "medkit")
local canRun = medSlot.OnCanRun
medSlot.OnCanRun = function(item) return item.isMedkit == true and canRun(item) end
ITEM.functions.SlotMed = medSlot

ITEM.functions.Slot6 = slot("В слот 6", "misc1")
ITEM.functions.Slot7 = slot("В слот 7", "misc2")
ITEM.functions.Slot8 = slot("В слот 8", "misc3")
ITEM.functions.Slot9 = slot("В слот 9", "misc4")
