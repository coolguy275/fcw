ITEM.name = "Военная сумка"
ITEM.description = "Сумка через плечо."
ITEM.model = "models/props_c17/briefcase001a.mdl"
ITEM.width = 2
ITEM.height = 2
ITEM.invWidth = 3
ITEM.invHeight = 2
ITEM.attach = {bone = "ValveBiped.Bip01_Spine2", pos = Vector(-2, -7, 0), ang = Angle(0, 90, 90), scale = 0.5}

-- здесь предмет уже объединён с base_bags
ix.mrp.SetupGear(ITEM)
