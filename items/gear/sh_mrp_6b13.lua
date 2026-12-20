ITEM.name = "Бронежилет 6Б13"
ITEM.description = "Общевойсковой бронежилет 6Б13."
ITEM.category = "Бронежилеты"
ITEM.width = 2
ITEM.height = 4
ITEM.mrpSlot = "body"
ITEM.durability = 150
ITEM.protection = 0.4

ITEM.model = ix.mrp.VestModel("6b13")
-- pos/ang используются, только если модель не крепится к скелету сама
ITEM.attach = {bone = "ValveBiped.Bip01_Spine2", pos = Vector(-2, 2, 0), ang = Angle(0, 90, 90), scale = 1}
