-- Компактная тёмная тема для существующего чата Helix/CustomChat.
-- Не подменяет обработчики сообщений, команд, вкладок, ввода или клавиатуры.
if (SERVER) then return end

local FONT = "mrpChatText"
local SMALL_FONT = "mrpChatSmall"
local SKINNED = setmetatable({}, {__mode = "k"})
local nextScan = 0

local function createChatFonts()
    local s = math.Clamp(ScrH() / 768, 0.8, 1.35)
    surface.CreateFont(FONT, {
        font = "Roboto", size = math.max(13, math.floor(15 * s + 0.5)),
        weight = 500, extended = true, antialias = true
    })
    surface.CreateFont(SMALL_FONT, {
        font = "Roboto", size = math.max(11, math.floor(12 * s + 0.5)),
        weight = 500, extended = true, antialias = true
    })
end

createChatFonts()
hook.Add("OnScreenSizeChanged", "mrpChatFonts", createChatFonts)

local function panelClass(panel)
    if (!IsValid(panel) or !panel.GetClassName) then return "" end
    return string.lower(panel:GetClassName() or "")
end

local function panelName(panel)
    if (!IsValid(panel) or !panel.GetName) then return "" end
    return string.lower(panel:GetName() or "")
end

local function stylePanel(panel)
    if (!IsValid(panel)) then return end
    local firstTime = !SKINNED[panel]
    if (firstTime) then SKINNED[panel] = true end

    local class = panelClass(panel)
    if (firstTime and (class == "dtextentry" or class == "ixtextentry")) then
        if (panel.SetFont) then panel:SetFont(FONT) end
        if (panel.SetTextColor) then panel:SetTextColor(Color(238, 238, 232)) end
        if (panel.SetCursorColor) then panel:SetCursorColor(Color(238, 238, 232)) end
        if (panel.SetHighlightColor) then panel:SetHighlightColor(Color(105, 105, 99, 150)) end
        panel.Paint = function(self, w, h)
            surface.SetDrawColor(10, 11, 11, 245)
            surface.DrawRect(0, 0, w, h)
            surface.SetDrawColor(155, 155, 145, 180)
            surface.DrawOutlinedRect(0, 0, w, h, 1)
            self:DrawTextEntryText(Color(238, 238, 232), Color(120, 120, 110), Color(238, 238, 232))
        end
    elseif (firstTime and (class == "dlabel" or class == "ixlabel")) then
        if (panel.SetFont) then panel:SetFont(SMALL_FONT) end
        if (panel.SetTextColor) then panel:SetTextColor(Color(220, 220, 213)) end
    elseif (firstTime and (class == "dbutton" or class == "ixbutton" or class == "dtab")) then
        if (panel.SetFont) then panel:SetFont(SMALL_FONT) end
        if (panel.SetTextColor) then panel:SetTextColor(Color(222, 222, 215)) end
        if (panel.GetText and panel.SetText) then
            local tab = string.upper(string.Trim(panel:GetText() or ""))
            local labels = {
                ["IC"] = "ЛОК", ["LOCAL"] = "ЛОК", ["LOCAL CHAT"] = "ЛОК",
                ["RADIO"] = "РАДИО", ["TEAM"] = "РАДИО",
                ["OOC"] = "ООС", ["GLOBAL"] = "ОБЩ", ["SAY"] = "ОБЩ",
                ["YELL"] = "КРИК", ["WHISPER"] = "ШЁПОТ",
                ["COMMAND"] = "КОМАНДОВАНИЕ"
            }
            if (labels[tab]) then panel:SetText(labels[tab]) end
        end
        panel.Paint = function(self, w, h)
            if (self:IsHovered()) then
                surface.SetDrawColor(255, 255, 255, 18)
                surface.DrawRect(0, 0, w, h)
            end
            if (self.GetToggle and self:GetToggle()) then
                surface.SetDrawColor(190, 190, 178, 170)
                surface.DrawRect(0, h - 2, w, 2)
            end
        end
    elseif (firstTime and (class == "dpanel" or class == "dscrollpanel" or class == "dlistlayout")) then
        -- Фон рисуется контейнером чата; внутренние панели не создают светлых карточек.
        panel.Paint = function() end
    elseif (firstTime and (class == "richtext" or class == "dhtml")) then
        -- RichText сохраняет штатную прокрутку и добавление цветных сегментов.
        if (panel.SetVerticalScrollbarEnabled) then panel:SetVerticalScrollbarEnabled(true) end
        if (panel.SetFontInternal) then panel:SetFontInternal(FONT) end
    end

    for _, child in ipairs(panel:GetChildren() or {}) do
        stylePanel(child)
    end
end

local function hasTextEntry(panel)
    if (!IsValid(panel)) then return false end
    for _, child in ipairs(panel:GetChildren() or {}) do
        local class = panelClass(child)
        if (class == "dtextentry" or class == "ixtextentry") then return true end
        if (hasTextEntry(child)) then return true end
    end
    return false
end

local function findChatPanel(panel, depth)
    if (!IsValid(panel) or depth > 5) then return nil end
    local name, class = panelName(panel), panelClass(panel)
    local namedChat = name:find("chat", 1, true) or class:find("chat", 1, true)
    if (namedChat and hasTextEntry(panel) and panel.GetChildren) then return panel end

    for _, child in ipairs(panel:GetChildren() or {}) do
        local found = findChatPanel(child, depth + 1)
        if (found) then return found end
    end
end

local function findPanelInValue(value, depth, visited)
    if (depth > 3 or value == nil) then return nil end
    if (IsValid(value) and value.GetChildren and hasTextEntry(value)) then return value end
    if (!istable(value) or visited[value]) then return nil end

    visited[value] = true
    for _, child in pairs(value) do
        local found = findPanelInValue(child, depth + 1, visited)
        if (found) then return found end
    end
end

local function styleChat()
    local panel = IsValid(ix.gui.chat) and ix.gui.chat or nil

    -- Сначала ищем именованную оболочку, затем панель, опубликованную самим CustomChat.
    if (!IsValid(panel)) then
        panel = findChatPanel(vgui.GetWorldPanel(), 0)
            or (CustomChat and findPanelInValue(CustomChat, 0, {}))
    end
    if (!IsValid(panel)) then return end

    local s = math.Clamp(ScrH() / 768, 0.8, 1.35)
    local width = math.min(math.floor(630 * s), math.floor(ScrW() * 0.48))
    local height = math.min(math.floor(190 * s), math.floor(ScrH() * 0.34))
    local x = math.floor(ScrW() * 0.02)
    local y = ScrH() - height - math.floor(112 * s)

    if (panel.mrpChatLayoutW != ScrW() or panel.mrpChatLayoutH != ScrH()
        or panel:GetWide() != width or panel:GetTall() != height
        or panel:GetX() != x or panel:GetY() != y) then
        panel:SetSize(width, height)
        panel:SetPos(x, y)
        panel.mrpChatLayoutW, panel.mrpChatLayoutH = ScrW(), ScrH()
    end

    stylePanel(panel)

    if (!panel.mrpChatPainted) then
        panel.mrpChatPainted = true
        panel:SetPaintBackground(false)
        panel.Paint = function(_, w, h)
            -- Чёрная/графитовая основа как у оригинального fcw, без оливковой заливки.
            surface.SetDrawColor(7, 8, 8, 218)
            surface.DrawRect(0, 0, w, h)
            surface.SetDrawColor(30, 31, 30, 238)
            surface.DrawRect(0, 0, w, math.max(20, 23 * math.Clamp(ScrH() / 768, 0.8, 1.35)))
            surface.SetDrawColor(190, 190, 178, 105)
            surface.DrawOutlinedRect(0, 0, w, h, 1)
        end
    end
end

hook.Add("Think", "mrpChatVisualStyle", function()
    if (CurTime() < nextScan) then return end
    nextScan = CurTime() + 0.4
    styleChat()
end)

hook.Add("OnScreenSizeChanged", "mrpChatLayout", function()
    nextScan = 0
    if (IsValid(ix.gui.chat)) then
        ix.gui.chat.mrpChatLayoutW = nil
    end
end)
