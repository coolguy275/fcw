if (SERVER) then return end

local M = ix.mrp
local TEAL, DARK = Color(0, 100, 104), Color(32, 32, 32, 240)

local function entries(column)
    local list = M.wardrobe[column]
    list = list and (list[M.Side(LocalPlayer())] or list) or {}

    local out = {}

    for _, id in ipairs(list) do
        if (ix.item.list[id]) then out[#out + 1] = ix.item.list[id] end
    end

    return out
end

net.Receive("mrpWardrobeOpen", function()
    if (IsValid(ix.gui.mrpWardrobe)) then ix.gui.mrpWardrobe:Remove() end

    local s = math.Clamp(ScrH() / 1080, 0.75, 2)
    local frame = vgui.Create("DFrame")
    ix.gui.mrpWardrobe = frame
    frame:SetSize(980 * s, 620 * s)
    frame:Center()
    frame:SetTitle("Шкаф с экипировкой")
    frame:MakePopup()

    -- "" - не менять, "none" - снять
    local choice = {uniform = "", armor = "", helmet = ""}
    local columns = {
        {"uniform", "Форма", false}, {"armor", "Броня", true}, {"helmet", "Шлем", true}
    }

    local width = (frame:GetWide() - 40 * s) / 3

    for index, data in ipairs(columns) do
        local column, title, removable = data[1], data[2], data[3]

        local holder = frame:Add("DPanel")
        holder:SetPos(10 * s + (index - 1) * (width + 10 * s), 34 * s)
        holder:SetSize(width, frame:GetTall() - 110 * s)
        holder.Paint = nil

        local label = holder:Add("DLabel")
        label:Dock(TOP)
        label:SetText(title)
        label:SetFont("ixMediumFont")
        label:SizeToContents()

        local scroll = holder:Add("DScrollPanel")
        scroll:Dock(FILL)

        local buttons = {}

        local function add(id, name, description, model)
            local button = scroll:Add("DButton")
            button:Dock(TOP)
            button:DockMargin(0, 4 * s, 0, 0)
            button:SetTall(64 * s)
            button:SetText("")
            buttons[#buttons + 1] = button

            if (model) then
                local icon = button:Add("ModelImage")
                icon:SetSize(56 * s, 56 * s)
                icon:SetPos(4 * s, 4 * s)
                icon:SetMouseInputEnabled(false)
                icon:SetModel(model)
            end

            button.Paint = function(this, w, h)
                surface.SetDrawColor(choice[column] == id and TEAL or DARK)
                surface.DrawRect(0, 0, w, h)
                surface.SetDrawColor(this:IsHovered() and color_white or Color(70, 80, 82))
                surface.DrawOutlinedRect(0, 0, w, h)
                draw.SimpleText(name, "ixSmallFont", 68 * s, 8 * s, color_white)
                draw.SimpleText(description, "ixSmallFont", 68 * s, 32 * s, Color(190, 190, 190))
            end

            button.DoClick = function() choice[column] = id end
        end

        add("", "Не менять", "Оставить как сейчас")
        if (removable) then add("none", "Снять", "Без " .. string.lower(title)) end

        for _, item in ipairs(entries(column)) do
            local protection = item.protection and string.format("Защита %d%%", item.protection * 100) or item.description
            add(item.uniqueID, item.name, protection, item.model != M.placeholderVest and item.model or nil)
        end
    end

    local take = frame:Add("DButton")
    take:SetPos(10 * s, frame:GetTall() - 66 * s)
    take:SetSize(frame:GetWide() - 20 * s, 54 * s)
    take:SetText("Выдать и надеть")
    take:SetFont("ixMediumFont")
    take.DoClick = function()
        net.Start("mrpWardrobeTake")
            net.WriteString(choice.uniform)
            net.WriteString(choice.armor)
            net.WriteString(choice.helmet)
        net.SendToServer()

        frame:Remove()
    end
end)
