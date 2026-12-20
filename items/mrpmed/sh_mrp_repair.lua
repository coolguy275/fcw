ITEM.name = "Ремкомплект брони"
ITEM.description = "Восстанавливает 50 прочности надетому жилету или каске."
ITEM.category = "Снаряжение"
ITEM.useTime = 10
ITEM.model = "models/props_c17/tools_wrench01a.mdl"

function ITEM:Apply(client)
    local equipped = ix.mrp.Equipped(client:GetCharacter():GetInventory())

    for _, slot in ipairs({"body", "head"}) do
        local target = equipped[slot]

        if (target and target.durability and target:GetData("dur", target.durability) < target.durability) then
            target:SetData("dur", math.min(target.durability, target:GetData("dur", target.durability) + (ix.mrp.HasSkill(client:GetCharacter(), "engineer") and 80 or 50)))
            return
        end
    end

    client:Notify("Нечего ремонтировать")
    return false
end
