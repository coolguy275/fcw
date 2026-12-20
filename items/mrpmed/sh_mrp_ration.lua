ITEM.name = "Сухой паёк"
ITEM.description = "Паёк. Восстанавливает силы."
ITEM.category = "Продовольствие"
ITEM.useTime = 4
ITEM.model = "models/props_junk/garbage_takeoutcarton001a.mdl"

function ITEM:Apply(client)
    client:SetLocalVar("stm", 100)
    ix.mrp.HealOverTime(client, 5, 1)
end
