if (SERVER) then return end

local PLUGIN = PLUGIN
local M = ix.mrp
local NAVY, EMPTY, LINE = Color(18, 24, 30, 245), Color(20, 22, 22, 235), Color(70, 80, 82)
local TEAL, PANEL, RED = Color(0, 100, 104), Color(36, 36, 31, 235), Color(255, 80, 80)

-- макет по экрану 1600x900
local SLOTS = {
    head = {"Голова", 16, 80, 79, 79}, extra = {"Подсумок", 112, 80, 79, 79},
    face = {"Лицо", 16, 197, 79, 79}, glasses = {"Очки", 112, 197, 79, 79},
    body = {"Броня", 16, 314, 79, 79}, back = {"Рюкзак", 112, 314, 79, 79},
    uniform = {"Форма", 16, 431, 79, 79}, hands = {"Руки", 112, 431, 79, 79},
    secondary = {"Пистолет", 16, 584, 125, 62, 3, "models/weapons/w_pistol.mdl"},
    melee = {"Холодное оружие", 160, 584, 125, 62, 4, "models/weapons/w_knife_t.mdl"},
    primary = {"Основное оружие", 16, 683, 262, 75, 1, "models/weapons/w_irifle.mdl"},
    heavy = {"Дополнительное оружие", 16, 791, 262, 75, 2, "models/weapons/w_smg1.mdl"},
    grenade = {"Граната", 560, 791, 79, 79, 5},
    misc1 = {"Различное", 648, 791, 79, 79, 6}, misc2 = {"Различное", 736, 791, 79, 79, 7},
    misc3 = {"Различное", 824, 791, 79, 79, 8}, misc4 = {"Различное", 911, 791, 79, 79, 9},
    medkit = {"Аптечка", 1007, 791, 79, 79, 0, "models/items/healthkit.mdl"}
}
local MISC = {misc1 = "Slot6", misc2 = "Slot7", misc3 = "Slot8", misc4 = "Slot9"}

local function scale() return math.min(ScrW() / 1600, ScrH() / 900) end

local function fonts()
    local s = scale()
    local function font(name, size, weight)
        surface.CreateFont(name, {font = "Roboto", size = math.max(12, math.floor(size * s)), weight = weight, extended = true})
    end
    font("mrpSmall", 14, 500)
    font("mrpBold", 14, 800)
    font("mrpLimb", 17, 800)
    font("mrpHead", 30, 500)
end

local function action(name, item)
    net.Start("ixInventoryAction")
        net.WriteString(name)
        net.WriteUInt(item.id, 32)
        net.WriteUInt(item.invID, 32)
        net.WriteTable({})
    net.SendToServer()
end

local function inventory()
    local character = LocalPlayer():GetCharacter()
    return character and character:GetInventory()
end

local function label(parent, x, y, text)
    local l = parent:Add("DLabel")
    l:SetPos(x, y)
    l:SetFont("mrpSmall")
    l:SetTextColor(color_white)
    l:SetText(text)
    l:SizeToContents()
    return l
end

-- значок снаряжения: модель по центру квадрата, камера подбирается под её размеры
local function fitIcon(parent)
    local view = parent:Add("DModelPanel")
    view:SetMouseInputEnabled(false)
    view:SetFOV(20)
    view.LayoutEntity = function() end

    function view:Fit(path)
        if (self.path == path) then return end
        self.path = path
        self:SetModel(path)

        local entity = self.Entity
        if (!IsValid(entity)) then return end

        local mins, maxs = entity:GetRenderBounds()
        local center, size = (mins + maxs) / 2, maxs - mins
        local radius = math.max(size.x, size.y, size.z, 1) / 2
        -- смотрим на самую широкую сторону модели
        local direction = size.x <= size.y and Vector(1, 0, 0.15) or Vector(0, 1, 0.15)
        direction:Normalize()

        self:SetLookAt(center)
        self:SetCamPos(center + direction * (radius / (0.75 * math.tan(math.rad(10))) * 1.15))
    end

    -- квадрат по центру ячейки любой формы
    function view:Place(w, h)
        local side = math.min(w, h) - 6
        self:SetSize(side, side)
        self:SetPos((w - side) / 2, (h - side) / 2)
    end

    return view
end

-- значки брони и касок в сетке; надетое и положенное в слот из сетки скрывается
local function fitGrid(grid)
    if (!IsValid(grid) or !grid.panels) then return end

    for _, panel in pairs(grid.panels) do
        local item = IsValid(panel) and panel:GetItemTable()

        if (item) then
            local used = item:GetData("equip") == true or item:GetData("quick") != nil

            if (panel:IsVisible() == used) then panel:SetVisible(!used) end

            if (!used and item.mrpSlot and !panel.mrpView) then
                panel.Icon:SetVisible(false)
                panel.mrpView = fitIcon(panel)
                panel.mrpView:Place(panel:GetSize())
                panel.mrpView:Fit(item:GetModel())
            end
        end
    end
end

local function slot(parent, id, info, s)
    local panel = parent:Add("DPanel")
    panel:SetPos(info[2] * s, (info[3] - 42) * s)
    panel:SetSize(info[4] * s, info[5] * s)
    label(parent, info[2] * s, (info[3] - 42 - 18) * s, info[1])

    local icon = panel:Add("ModelImage")
    local size = math.min(panel:GetWide() - 4, panel:GetTall() * (panel:GetWide() > panel:GetTall() and 1.7 or 1) - 4)
    icon:SetSize(size, size)
    icon:SetPos((panel:GetWide() - size) / 2, (panel:GetTall() - size) / 2)
    icon:SetMouseInputEnabled(false)

    local view = fitIcon(panel)
    view:Place(panel:GetSize())

    local function show(item)
        -- модель берётся у самого предмета: подобранная броня хранит свою
        local model = item and item:GetModel() or info[7]
        local gear = item != nil
        view:SetVisible(gear)
        if (gear) then view:Fit(model) end
        icon:SetVisible(!gear and model != nil)
        icon:SetAlpha(item and 255 or 35) -- бледный силуэт в пустой ячейке
        if (!gear and model) then icon:SetModel(model) end
        panel:SetTooltip(item and item.name or false)
    end
    show()

    panel.Think = function(this)
        local inv = inventory()
        local item = inv and M.Equipped(inv)[id]

        if (item != this.item) then
            this.item = item
            show(item)
        end
    end

    panel.Paint = function(this, w, h)
        surface.SetDrawColor(this.item and NAVY or EMPTY)
        surface.DrawRect(0, 0, w, h)
        surface.SetDrawColor(this:IsHovered() and color_white or (this.item and Color(130, 30, 34) or LINE))
        surface.DrawOutlinedRect(0, 0, w, h)
    end

    panel.PaintOver = function(this, w, h)
        local item = this.item
        if (info[6]) then draw.SimpleText(info[6], "mrpSmall", w - 4, 1, color_white, TEXT_ALIGN_RIGHT) end
        if (!item) then return end

        if (item.isWeapon) then
            local weapon = LocalPlayer():GetWeapon(item.class)
            local ammo = IsValid(weapon) and weapon:Clip1() or item:GetData("ammo", 0)

            if (ammo >= 0) then
                draw.SimpleText(ammo, "mrpSmall", w - 4, h - 2, color_white, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
            end
        end
    end

    panel.OnMousePressed = function(this)
        if (this.item) then action(this.item:GetData("quick") and "Use" or "EquipUn", this.item) end
    end

    -- имя приёмника как у сетки Helix, иначе предмет выпадет на землю
    panel:Receiver("ixInventoryItem", function(this, panels, bDropped)
        if (!bDropped) then return end

        local dragged = panels[1]
        local inv = dragged and ix.item.inventories[dragged.inventoryID]
        local item = inv and inv:GetItemAt(dragged.gridX, dragged.gridY)

        if (item and M.SlotOf(item) == id) then
            action("Equip", item)
        elseif (item and MISC[id] and item.functions.Slot6) then
            action(MISC[id], item)
        elseif (item and id == "medkit" and item.functions.SlotMed) then
            action("SlotMed", item)
        end
    end)
end

local function stats(parent, s)
    local panel = parent:Add("DPanel")
    panel:SetPos(1264 * s, 20 * s)
    panel:SetSize(288 * s, 280 * s)
    panel.Paint = function(_, w, h)
        surface.SetDrawColor(PANEL)
        surface.DrawRect(0, 0, w, h)

        local client = LocalPlayer()
        local c = client:GetCharacter()
        if (!c or !c:GetInventory()) then return end

        local y = 12 * s
        local function title(text)
            draw.SimpleText(text, "mrpBold", 17 * s, y, color_white)
            y = y + 26 * s
        end
        local function row(name, value)
            surface.SetDrawColor(255, 255, 255)
            surface.DrawOutlinedRect(17 * s, y + 3 * s, 10 * s, 10 * s)
            draw.SimpleText(name, "mrpBold", 38 * s, y, color_white)
            draw.SimpleText(value, "mrpBold", w - 16 * s, y, color_white, TEXT_ALIGN_RIGHT)
            y = y + 24 * s
        end

        local kills, deaths = c:GetData("kills", 0), c:GetData("deaths", 0)

        title("СТАТИСТИКА")
        row("ID Персонажа", c:GetID())
        row("Убийства", kills)
        row("Смерти", deaths)
        row("K/D", math.Round(kills / math.max(deaths, 1), 2))
        y = y + 8 * s
        title("АТРИБУТЫ")
        row("Сила", math.Round(c:GetAttribute("str", 0), 3))
        row("Выносливость", math.Round(c:GetAttribute("end", 0), 3))
    end
end

local EFFECTS = {
    head = "Понижена точность, нарушена координация", larm = "Дрожит прицел", rarm = "Дрожит прицел",
    lleg = "Снижена скорость", rleg = "Снижена скорость"
}
local LIMB_POS = {head = {90, 0}, larm = {0, 72}, rarm = {168, 72}, lleg = {0, 140}, rleg = {168, 140}}

local function health(parent, s)
    local panel = parent:Add("DPanel")
    panel:SetPos(1256 * s, 576 * s)
    panel:SetSize(328 * s, 270 * s)

    -- показанное значение плавно догоняет настоящее: после лечения зелёная полоса заметно наполняется
    local shown = {}

    panel.Paint = function(_, w, h)
        local c = LocalPlayer():GetCharacter()
        if (!c) then return end

        draw.SimpleText("Состояние здоровья", "mrpHead", w / 2, 0, color_white, TEXT_ALIGN_CENTER)
        local hint

        for id, pos in pairs(LIMB_POS) do
            local x, y, value = pos[1] * s, (pos[2] + 48) * s, M.Limb(c, id)
            shown[id] = math.Approach(shown[id] or value, value, FrameTime() * 60)

            surface.SetDrawColor(10, 8, 8, 215)
            surface.DrawRect(x, y, 156 * s, 60 * s)
            draw.SimpleText(M.limbs[id], "mrpLimb", x + 12 * s, y + 8 * s, color_white)

            -- полоса показывает состояние всегда: зелёная, при ушибе жёлтая, при переломе красная
            local color = value >= 70 and Color(0, 230, 50) or (value >= 30 and Color(235, 190, 40) or RED)
            surface.SetDrawColor(40, 40, 40, 220)
            surface.DrawRect(x + 12 * s, y + 38 * s, 130 * s, 8 * s)
            surface.SetDrawColor(color)
            surface.DrawRect(x + 12 * s, y + 38 * s, 130 * s * math.Clamp(shown[id], 0, 100) / 100, 8 * s)

            if (value < 70) then
                draw.SimpleText(value < 30 and "ПЕРЕЛОМ" or "УШИБ", "mrpLimb", x + 12 * s, y + 20 * s, RED)
                hint = hint or M.limbs[id] .. ": " .. EFFECTS[id]
            end
        end

        if (hint) then draw.SimpleText(hint, "mrpSmall", w / 2, 254 * s, RED, TEXT_ALIGN_CENTER) end
    end
end

-- ===== Оружие в руках на модели персонажа (предпросмотр в меню) =====
local WEAPON_ORDER = {"primary", "heavy", "secondary", "melee", "grenade"}
local WEAPON_LABEL = {primary = "1", heavy = "2", secondary = "3", melee = "4", grenade = "5"}
local WEAPON_KEY = {primary = 1, heavy = 2, secondary = 3, melee = 4, grenade = 5}

-- тип хвата -> анимация стойки у моделей игроков HL2MP
local HOLD_SEQ = {
    ar2 = "idle_ar2", smg = "idle_smg1", smg1 = "idle_smg1", pistol = "idle_pistol", revolver = "idle_revolver",
    shotgun = "idle_shotgun", rpg = "idle_rpg", crossbow = "idle_crossbow", grenade = "idle_grenade",
    melee = "idle_melee", melee2 = "idle_melee2", knife = "idle_knife", fist = "idle_fist",
    physgun = "idle_physgun", passive = "idle_passive", normal = "idle_all_01"
}

-- у стандартных HL2-оружий хват не читается из Lua, поэтому таблица по классу
local CLASS_HOLD = {
    weapon_ar2 = "ar2", weapon_smg1 = "smg", weapon_pistol = "pistol", weapon_357 = "revolver",
    weapon_shotgun = "shotgun", weapon_rpg = "rpg", weapon_crossbow = "crossbow", weapon_frag = "grenade",
    weapon_crowbar = "melee", weapon_stunstick = "melee"
}

local chosenSlot -- какое оружие игрок выбрал кнопкой в меню

local function holdSequence(entity, item)
    if (item) then
        local weapon = LocalPlayer():GetWeapon(item.class)
        local hold = IsValid(weapon) and weapon.GetHoldType and weapon:GetHoldType() or ""

        if (hold == "" or !HOLD_SEQ[hold]) then hold = CLASS_HOLD[item.class] or "ar2" end

        local sequence = entity:LookupSequence(HOLD_SEQ[hold] or "idle_ar2")
        if (sequence > 0) then return sequence end
    end

    return entity:LookupSequence("idle_all_01")
end

-- какое оружие показывать в руках: выбранное в меню, иначе то, что реально в руках, иначе первое надетое
local function previewItem()
    local inv = inventory()
    if (!inv) then return end

    local equipped = M.Equipped(inv)

    if (chosenSlot == "ix_hands" or chosenSlot == "ix_keys") then return end
    if (chosenSlot and equipped[chosenSlot]) then return equipped[chosenSlot] end

    local active = LocalPlayer():GetActiveWeapon()

    if (IsValid(active)) then
        local class = active:GetClass()
        if (class == "ix_hands" or class == "ix_keys" or class == "mrp_radio") then return end

        for _, id in ipairs(WEAPON_ORDER) do
            if (equipped[id] and equipped[id].class == active:GetClass()) then return equipped[id] end
        end
    end

    for _, id in ipairs(WEAPON_ORDER) do
        if (equipped[id]) then return equipped[id] end
    end
end

local function build(container)
    local s = scale()
    chosenSlot = nil
    local root = container:Add("DPanel")
    root:SetSize(1600 * s, 858 * s)
    root:SetPos((container:GetWide() - 1600 * s) / 2, 0)
    root.Paint = nil

    local yaw = 0
    local model = root:Add("DModelPanel")
    model:SetPos(290 * s, 20 * s)
    model:SetSize(390 * s, 830 * s)
    model:SetModel(LocalPlayer():GetModel())
    model:SetFOV(17)
    model:SetLookAt(Vector(0, 0, 36))
    model:SetCamPos(Vector(160, 0, 38))
    local weaponModel, weaponPath, shownItem

    local function dropWeaponModel()
        if (IsValid(weaponModel)) then weaponModel:Remove() end
        weaponModel, weaponPath = nil, nil
    end

    model.LayoutEntity = function(this, entity)
        entity:SetAngles(Angle(0, yaw, 0))
        if (entity:GetModel() != LocalPlayer():GetModel()) then this:SetModel(LocalPlayer():GetModel()) return end

        entity:SetSkin(LocalPlayer():GetSkin())
        for i = 0, #LocalPlayer():GetMaterials() - 1 do
            entity:SetSubMaterial(i, LocalPlayer():GetSubMaterial(i))
        end
        for _, group in ipairs(LocalPlayer():GetBodyGroups()) do
            entity:SetBodygroup(group.id, LocalPlayer():GetBodygroup(group.id))
        end

        local item = previewItem()
        local path = item and item.model and string.lower(item.model)

        if (!path) then
            dropWeaponModel()
        elseif (!IsValid(weaponModel) or weaponPath != path) then
            dropWeaponModel()
            weaponModel = ClientsideModel(item.model, RENDERGROUP_OPAQUE)

            if (IsValid(weaponModel)) then
                weaponModel:SetNoDraw(true)
                weaponPath = path
            end
        end

        -- стойка с оружием вместо T-позы
        if (item != shownItem or entity:GetSequence() <= 0) then
            shownItem = item
            local sequence = holdSequence(entity, item)
            if (sequence > 0) then entity:SetSequence(sequence) end
        end

        this:RunAnimation()
    end
    model.PostDrawModel = function(_, entity)
        M.DrawGear(entity, LocalPlayer():GetNetVar("mrpGear"), LocalPlayer():GetNetVar("mrpSide"))

        if (IsValid(weaponModel)) then
            entity:SetupBones()
            if (M.PlaceInHand(entity, weaponModel)) then weaponModel:DrawModel() end
        end
    end
    model.OnRemove = dropWeaponModel

    -- подпись под моделью: что сейчас в руках
    model.PaintOver = function(_, w, h)
        local item = previewItem()
        draw.SimpleText(item and ("В руках: " .. item.name) or "В руках: ничего", "mrpBold", w / 2, 4 * s,
            color_white, TEXT_ALIGN_CENTER)
    end

    -- кнопки выбора оружия (то же, что клавиши 1-5 в игре)
    for index, id in ipairs(WEAPON_ORDER) do
        local pick = root:Add("DButton")
        pick:SetPos((296 + (index - 1) * 50) * s, 800 * s)
        pick:SetSize(46 * s, 34 * s)
        pick:SetText("")
        pick.Paint = function(this, w, h)
            local inv = inventory()
            local item = inv and M.Equipped(inv)[id]
            local active = item and previewItem() == item

            surface.SetDrawColor(active and TEAL or Color(32, 32, 32, 240))
            surface.DrawRect(0, 0, w, h)
            surface.SetDrawColor(this:IsHovered() and color_white or (item and Color(130, 30, 34) or LINE))
            surface.DrawOutlinedRect(0, 0, w, h)
            draw.SimpleText(WEAPON_LABEL[id], "mrpBold", w / 2, h / 2, item and color_white or Color(120, 120, 120),
                TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        pick.DoClick = function()
            local inv = inventory()
            if (!inv or !M.Equipped(inv)[id]) then return end

            chosenSlot = id
            net.Start("mrpHotkey")
                net.WriteUInt(WEAPON_KEY[id], 4)
            net.SendToServer()
        end
    end

    -- пустые руки и ключи
    for _, data in ipairs({{"ix_hands", "Руки", 296, 56}, {"ix_keys", "Ключи", 356, 64}}) do
        local pick = root:Add("DButton")
        pick:SetPos(data[3] * s, 760 * s)
        pick:SetSize(data[4] * s, 34 * s)
        pick:SetText("")
        pick.Paint = function(this, w, h)
            surface.SetDrawColor(chosenSlot == data[1] and TEAL or Color(32, 32, 32, 240))
            surface.DrawRect(0, 0, w, h)
            surface.SetDrawColor(this:IsHovered() and color_white or LINE)
            surface.DrawOutlinedRect(0, 0, w, h)
            draw.SimpleText(data[2], "mrpBold", w / 2, h / 2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        pick.DoClick = function()
            chosenSlot = data[1]
            net.Start("mrpDraw")
                net.WriteString(data[1])
            net.SendToServer()
        end
    end

    for _, button in ipairs({{"<", 300, -30}, {">", 626, 30}}) do
        local rotate = root:Add("DButton")
        rotate:SetPos(button[2] * s, 60 * s)
        rotate:SetSize(44 * s, 44 * s)
        rotate:SetText(button[1])
        rotate:SetTextColor(color_white)
        rotate.Paint = function(_, w, h)
            surface.SetDrawColor(32, 32, 32, 240)
            surface.DrawRect(0, 0, w, h)
            surface.SetDrawColor(TEAL)
            surface.DrawOutlinedRect(0, 0, w, h)
        end
        rotate.DoClick = function() yaw = yaw + button[3] end
    end

    for id, data in pairs(SLOTS) do slot(root, id, data, s) end
    stats(root, s)
    health(root, s)

    local scroll = root:Add("DScrollPanel")
    scroll:SetPos(685 * s, 12 * s)
    scroll:SetSize(570 * s, 718 * s)
    ix.gui.menuInventoryContainer = scroll:GetCanvas()

    local inv = inventory()
    if (!inv) then return end

    local cell = math.floor(540 * s / inv.w)
    local grid = scroll:Add("ixInventory")
    grid:SetPos(0, 0)
    grid:SetDraggable(false)
    grid:SetSizable(false)
    grid:SetTitle(nil)
    grid.bNoBackgroundBlur = true
    grid:SetIconSize(cell)
    grid:SetInventory(inv)
    ix.gui.inv1 = grid

    -- ячейки только надетого рюкзака
    local bagPanel, shown
    scroll.Think = function()
        fitGrid(grid)
        fitGrid(bagPanel)

        local current = inventory()
        local bag = current and M.Equipped(current).back
        local id = bag and bag:GetData("id")

        if (id == shown) then return end
        shown = id
        if (IsValid(bagPanel)) then bagPanel:Remove() end

        local bagInv = id and ix.item.inventories[id]
        if (!bagInv or !bagInv.slots) then shown = nil return end

        bagPanel = scroll:Add("ixInventory")
        bagPanel:SetDraggable(false)
        bagPanel:SetSizable(false)
        bagPanel:SetIconSize(cell)
        bagPanel:SetInventory(bagInv)
        bagPanel:SetTitle(bag.name)
        bagPanel:SetPos(0, grid:GetTall() + 10)
        ix.gui["inv" .. id] = bagPanel
    end
end

-- ===== Окно TAB с вкладками =====
local function openMenu()
    if (IsValid(ix.gui.mrpMenu)) then ix.gui.mrpMenu:Remove() end
    fonts()

    local s = scale()
    local frame = vgui.Create("EditablePanel")
    ix.gui.mrpMenu = frame
    frame:SetSize(ScrW(), ScrH())
    frame:MakePopup()
    frame.opened = CurTime()
    frame.Paint = function(this, w, h)
        surface.SetDrawColor(14, 9, 6, 215)
        surface.DrawRect(0, 0, w, h)
        surface.SetDrawColor(0, 0, 0, 180)
        surface.DrawRect(0, 0, w, 42 * s)
    end
    frame.OnKeyCodePressed = function(this, key)
        if (key == KEY_TAB and CurTime() - this.opened > 0.2) then this:Remove() end
    end
    frame.Think = function(this)
        if (gui.IsGameUIVisible() or !LocalPlayer():Alive()) then
            gui.HideGameUI()
            this:Remove()
        end
    end
    frame.OnRemove = function() CloseDermaMenus() end

    local content = frame:Add("DPanel")
    content:SetPos(0, 42 * s)
    content:SetSize(ScrW(), ScrH() - 42 * s)
    content.Paint = nil

    local active
    local function button(text, x, w, id, click)
        local b = frame:Add("DButton")
        b:SetPos(x * s, 0)
        b:SetSize(w * s, 41 * s)
        b:SetText("")
        b.Paint = function(this, bw, bh)
            if (active == id or this:IsHovered()) then
                surface.SetDrawColor(TEAL)
                surface.DrawRect(0, 0, bw, bh)
            end
            draw.SimpleText(text, "mrpBold", bw / 2, bh / 2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        b.DoClick = click
    end

    local function open(id)
        active = id
        content:Clear()
        CloseDermaMenus()

        if (id == "inv") then
            build(content)
        elseif (id == "rules") then
            local text = M.RulesText(content)
            text:SetPos(60 * s, 30 * s)
            text:SetSize(ScrW() - 120 * s, content:GetTall() - 60 * s)
        else
            -- список игроков и настройки берутся из самого Helix
            local holder = content:Add("DPanel")
            holder:SetPos(ScrW() * 0.15, 20 * s)
            holder:SetSize(ScrW() * 0.7, content:GetTall() - 40 * s)
            holder.Paint = nil

            local tabs = {}
            hook.Run("CreateMenuButtons", tabs)
            local tab = tabs[id]

            if (isfunction(tab)) then
                tab(holder)
            elseif (tab and tab.Create) then
                tab:Create(holder)
            end

            for _, child in ipairs(holder:GetChildren()) do child:Dock(FILL) end
        end
    end

    button("←", 0, 100, "back", function() frame:Remove() end)
    button("Инвентарь", 140, 104, "inv", function() open("inv") end)
    button("Игроки", 250, 98, "scoreboard", function() open("scoreboard") end)
    button("Настройки", 354, 100, "settings", function() open("settings") end)
    button("Правила", 460, 96, "rules", function() open("rules") end)
    -- персонажи, справка и админ-разделы остаются в стандартном меню
    button("Ещё", 562, 80, "more", function()
        frame:Remove()
        vgui.Create("ixMenu")
    end)

    open("inv")
end

function PLUGIN:ScoreboardShow()
    if (!LocalPlayer():GetCharacter()) then return end

    if (IsValid(ix.gui.mrpMenu)) then
        ix.gui.mrpMenu:Remove()
    elseif (LocalPlayer():Alive()) then
        openMenu()
    end

    return true
end
