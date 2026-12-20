if (SERVER) then return end

local PLUGIN = PLUGIN
local M = ix.mrp
local cache = setmetatable({}, {__mode = "k"})

-- режим для слабых ПК: снаряжение и повязки рисуются только вблизи (Настройки -> Military RP)
ix.option.Add("mrpLowSpec", ix.type.bool, false, {category = "Military RP"})
local function lowSpec() return ix.option.Get("mrpLowSpec", false) end

-- ===== Экипировка и повязки на модели =====
local function clear(entity)
    for _, model in pairs(cache[entity] and cache[entity].models or {}) do SafeRemoveEntity(model) end
    cache[entity] = nil
end

function M.DrawGear(entity, gear, side)
    -- далёкое снаряжение не рисуется (на слабых ПК ещё ближе)
    local limit = lowSpec() and 500 or 900
    local distance = entity:GetPos():DistToSqr(EyePos())
    if ((entity:IsPlayer() or entity:GetNetVar("mrpBody")) and distance > limit * limit) then return end

    local data = cache[entity]

    if (!data or data.gear != gear) then
        clear(entity)
        data = {gear = gear, models = {}}

        for slot, id, path in string.gmatch(gear or "", "(%w+)=([%w_]+):([^;]*);") do
            local item = ix.item.list[id]
            local file_ = item and (path != "" and path or item.model)
            -- чемодан-заглушку вместо жилета на персонаже не рисуем
            local model = file_ and file_ != M.placeholderVest and !M.GearOnModel(entity, slot) and ClientsideModel(file_)

            if (IsValid(model)) then
                model:SetNoDraw(true)
                model:SetModelScale(item.attach.scale)
                model.attach = item.attach

                -- модель со скелетом персонажа садится на тело сама (bonemerge)
                if (model:LookupBone("ValveBiped.Bip01_Spine2")) then
                    model.merge = true
                    model:SetModelScale(1)
                end
                data.models[#data.models + 1] = model
            end
        end

        cache[entity] = data
    end

    entity:SetupBones()

    for _, model in ipairs(data.models) do
        local bone = entity:LookupBone(model.attach.bone)
        local matrix = bone and entity:GetBoneMatrix(bone)

        if (model.merge) then
            model:SetParent(entity)
            model:AddEffects(EF_BONEMERGE)
            model:DrawModel()
        elseif (matrix) then
            local pos, ang = LocalToWorld(model.attach.pos, model.attach.ang, matrix:GetTranslation(), matrix:GetAngles())
            model:SetRenderOrigin(pos)
            model:SetRenderAngles(ang)
            model:SetupBones()
            model:DrawModel()
        end
    end

    -- белые повязки только у РФ; сторона берётся из фракции, если сетевая переменная ещё не пришла
    side = side or (entity:IsPlayer() and M.Side(entity) or nil)

    if (!M.sides[side] or !M.sides[side].armband or distance > 400 * 400 or lowSpec()) then return end

    -- белые круглые повязки: на плече и на голени
    for _, band in ipairs({{"ValveBiped.Bip01_R_UpperArm", 5, 3.7, 3}, {"ValveBiped.Bip01_L_Calf", 8, 3.7, 3}}) do
        local bone = entity:LookupBone(band[1])
        local matrix = bone and entity:GetBoneMatrix(bone)

        if (matrix) then
            local color = M.bands[string.lower(entity:GetModel() or "")] or M.sides[side].armband
            M.DrawBand(matrix:GetTranslation(), matrix:GetAngles(), band[2], band[3], band[4], color)
        end
    end
end

-- кольцо вокруг оси кости (локальная X): гладкая окружность, мягкое затенение и скруглённые края
local SEGMENTS = 32
local ring = {}

for i = 0, SEGMENTS do
    local a = (i / SEGMENTS) * math.pi * 2
    ring[i] = {math.cos(a), math.sin(a)}
end

local BEVEL = 0.4

function M.DrawBand(origin, angles, offset, radius, width, color)
    local forward, right, up = angles:Forward(), -angles:Right(), angles:Up()
    -- профиль повязки: {сдвиг вдоль кости, радиус, яркость}
    local profile = {
        {0, radius - 0.2, 0.82}, {BEVEL, radius, 1},
        {width - BEVEL, radius, 1}, {width, radius - 0.2, 0.82}
    }

    -- цвет задаётся в каждой вершине, поэтому переходы плавные, без граней
    local function vertex(k, p)
        local f = p[3] * (0.8 + 0.2 * ring[k][2])

        mesh.Position(origin + forward * (offset + p[1]) + right * (ring[k][1] * p[2]) + up * (ring[k][2] * p[2]))
        mesh.Color(color.r * f, color.g * f, color.b * f, 255)
        mesh.AdvanceVertex()
    end

    render.SetColorMaterial()
    render.CullMode(MATERIAL_CULLMODE_NONE)
    mesh.Begin(MATERIAL_QUADS, SEGMENTS * (#profile - 1))

    for j = 1, #profile - 1 do
        for k = 0, SEGMENTS - 1 do
            vertex(k, profile[j])
            vertex(k, profile[j + 1])
            vertex(k + 1, profile[j + 1])
            vertex(k + 1, profile[j])
        end
    end

    mesh.End()
    render.CullMode(MATERIAL_CULLMODE_CCW)
end

-- ===== Оружие в кисти, а не у ног =====
local HAND = "ValveBiped.Bip01_R_Hand"

function M.PlaceInHand(owner, model)
    local bone = owner:LookupBone(HAND)
    local hand = bone and owner:GetBoneMatrix(bone)
    if (!hand) then return false end

    if (model.mrpGrip == nil) then
        model:SetPos(vector_origin)
        model:SetAngles(angle_zero)
        model:InvalidateBoneCache()
        model:SetupBones()

        local own = model:LookupBone(HAND)
        local grip = own and model:GetBoneMatrix(own)
        model.mrpGrip = grip and grip:GetInverseTR() or false
    end

    local position, angles

    if (model.mrpGrip) then
        local matrix = hand * model.mrpGrip
        position, angles = matrix:GetTranslation(), matrix:GetAngles()
    else
        position, angles = LocalToWorld(Vector(4, -1.5, 0), Angle(0, 0, 180), hand:GetTranslation(), hand:GetAngles())
    end

    model:SetPos(position)
    model:SetAngles(angles)
    model:InvalidateBoneCache()
    model:SetupBones()

    return true
end

-- у части моделей персонажей нет точки крепления оружия: тогда рисуем его в кисти сами
local held = setmetatable({}, {__mode = "k"})
local function hidden() end

local function drawHeld(client)
    local weapon = client:GetActiveWeapon()
    if (!IsValid(weapon) or weapon:GetClass() == "mrp_radio") then return end

    local path = weapon:GetModel()
    if (!path or path == "" or client:LookupAttachment("anim_attachment_RH") > 0 or weapon:LookupBone(HAND)) then return end

    local model = held[client]

    if (!IsValid(model) or model:GetModel() != path) then
        SafeRemoveEntity(model)
        model = ClientsideModel(path)
        if (!IsValid(model)) then return end
        model:SetNoDraw(true)
        held[client] = model
    end

    weapon.RenderOverride = hidden
    if (M.PlaceInHand(client, model)) then model:DrawModel() end
end

function PLUGIN:PostPlayerDraw(client)
    if (!client:GetCharacter()) then return end

    M.DrawGear(client, client:GetNetVar("mrpGear"), client:GetNetVar("mrpSide"))
    drawHeld(client)
end

local bodies = {}

timer.Create("mrpBodies", 1, 0, function()
    bodies = {}

    for _, entity in ipairs(ents.FindByClass("prop_ragdoll")) do
        if (entity:GetNetVar("mrpBody")) then bodies[#bodies + 1] = entity end
    end

    for entity in pairs(cache) do
        if (!IsValid(entity)) then clear(entity) end
    end
end)

function PLUGIN:PostDrawOpaqueRenderables(_, bSkybox)
    if (bSkybox) then return end

    for _, entity in ipairs(bodies) do
        if (IsValid(entity)) then M.DrawGear(entity, entity:GetNetVar("mrpGear"), entity:GetNetVar("mrpSide")) end
    end
end

-- ===== Плашка игрока при наведении (вместо подсказки Helix) =====
surface.CreateFont("mrpName", {font = "Roboto", size = math.max(18, ScreenScale(7)), weight = 800, extended = true})
surface.CreateFont("mrpDesc", {font = "Roboto", size = math.max(15, ScreenScale(5.5)), weight = 500, extended = true})

local plate, plateAlpha, plateText, plateMarkup = nil, 0, nil, nil

hook.Add("HUDPaint", "mrpNameplate", function()
    local client = LocalPlayer()
    if (!client:GetCharacter() or !client:Alive() or vgui.CursorVisible()) then return end

    local target = client:GetEyeTrace().Entity
    local visible = IsValid(target) and target:IsPlayer() and target:Alive() and target:GetCharacter()
        and !target:GetNoDraw() and target:GetPos():DistToSqr(client:GetPos()) <= M.infoDistance ^ 2

    if (visible) then
        local description = target:GetCharacter():GetDescription()

        -- разметка текста пересчитывается только при смене описания
        if (plateText != description) then
            plateText = description
            plateMarkup = markup.Parse("<font=mrpDesc><color=235,235,235>" .. markup.Escape(description) .. "</color></font>",
                math.min(620, ScrW() * 0.5))
        end

        plate = {
            -- незнакомого видно только по описанию
            target = target,
            name = M.Knows(client, target) and M.FullName(target) or nil,
            text = plateMarkup
        }
    end

    plateAlpha = math.Approach(plateAlpha, visible and 1 or 0, FrameTime() * 5)
    if (plateAlpha <= 0 or !plate) then return end

    surface.SetFont("mrpName")
    local x, y = ScrW() / 2, ScrH() * 0.6
    local nameHeight = 0

    surface.SetAlphaMultiplier(plateAlpha)

    if (plate.name) then
        local nameWidth
        nameWidth, nameHeight = surface.GetTextSize(plate.name)
        local side = M.sides[M.Side(plate.target)]
        local c = side and side.color or Color(175, 32, 32)
        surface.SetDrawColor(c.r * 0.7, c.g * 0.7, c.b * 0.7, 225)
        surface.DrawRect(x - (nameWidth + 28) / 2, y, nameWidth + 28, nameHeight + 8)
        surface.SetDrawColor(c.r, c.g, c.b, 255)
        surface.DrawRect(x - (nameWidth + 28) / 2, y, 4, nameHeight + 8)
        draw.SimpleText(plate.name, "mrpName", x, y + 4, color_white, TEXT_ALIGN_CENTER)
        nameHeight = nameHeight + 3
    end

    local dw, dh = plate.text:GetWidth() + 24, plate.text:GetHeight() + 10
    local dy = y + nameHeight + 8
    surface.SetDrawColor(10, 10, 10, 190)
    surface.DrawRect(x - dw / 2, dy, dw, dh)
    plate.text:Draw(x - plate.text:GetWidth() / 2, dy + 5, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, 255 * plateAlpha)
    surface.SetAlphaMultiplier(1)
end)

-- ===== HUD: угловая панель с сегментными шкалами и компасная лента =====
function PLUGIN:ShouldHideBars()
    return true
end

local function hudScale() return math.Clamp(ScrH() / 1080, 0.75, 2.5) end

local function createHudFonts()
    local s = hudScale()
    surface.CreateFont("mrpHud", {font = "Roboto", size = math.floor(16 * s + 0.5), weight = 600, extended = true, antialias = true})
    surface.CreateFont("mrpHudSm", {font = "Roboto", size = math.floor(12 * s + 0.5), weight = 700, extended = true, antialias = true})
    surface.CreateFont("mrpHudNum", {font = "Roboto", size = math.floor(26 * s + 0.5), weight = 800, extended = true, antialias = true})
end

createHudFonts()
hook.Add("OnScreenSizeChanged", "mrpHudFonts", createHudFonts)

local HP_OK, HP_MID, HP_LOW = Color(120, 200, 90), Color(230, 170, 50), Color(215, 55, 45)
local STM_COLOR, STM_TIRED = Color(214, 190, 120), Color(120, 120, 120)
local PANEL_BG, PANEL_EDGE = Color(10, 12, 10, 175), Color(255, 255, 255, 28)
local DIM = Color(255, 255, 255, 120)
local SHADOW = Color(0, 0, 0, 200)
local ARMOR_COLOR = Color(150, 175, 195)

-- прямоугольник со срезанным верхним левым и нижним правым углом
local function cutPanel(x, y, w, h, c, color)
    draw.NoTexture()
    surface.SetDrawColor(color)
    surface.DrawPoly({
        {x = x + c, y = y}, {x = x + w, y = y}, {x = x + w, y = y + h - c},
        {x = x + w - c, y = y + h}, {x = x, y = y + h}, {x = x, y = y + c}
    })
end

-- косая шкала (параллелограмм): подложка, заливка, засечки четвертей
local function slantBar(x, y, w, h, fraction, color, back, ticks)
    local sl = math.floor(h * 0.7)
    local fw = w * math.Clamp(fraction, 0, 1)

    draw.NoTexture()
    surface.SetDrawColor(back)
    surface.DrawPoly({{x = x + sl, y = y}, {x = x + w + sl, y = y}, {x = x + w, y = y + h}, {x = x, y = y + h}})

    if (fw > 0) then
        surface.SetDrawColor(color)
        surface.DrawPoly({{x = x + sl, y = y}, {x = x + fw + sl, y = y}, {x = x + fw, y = y + h}, {x = x, y = y + h}})
    end

    if (ticks) then
        surface.SetDrawColor(0, 0, 0, 170)
        for i = 1, 3 do
            local tx = x + w * i / 4
            surface.DrawLine(tx + sl, y, tx, y + h)
        end
    end
end

-- цвет части тела по её состоянию (0-100)
local function limbColor(value)
    if (value >= 70) then return Color(205, 225, 195, 235) end
    if (value >= 30) then return Color(235, 175, 55, 240) end
    return Color(220, 55, 45, 245)
end

-- силуэт бойца: каждая часть тела окрашена по ранениям
local function drawFigure(x, y, k, character, hpNow)
    local parts = {
        {"head", 15, 0, 14, 14}, {"torso", 11, 16, 22, 28},
        {"larm", 1, 16, 8, 27}, {"rarm", 35, 16, 8, 27},
        {"lleg", 11, 46, 10, 30}, {"rleg", 23, 46, 10, 30}
    }

    for _, p in ipairs(parts) do
        local value = p[1] == "torso" and hpNow * 100 or M.Limb(character, p[1])
        local px, py, pw, ph = x + p[2] * k, y + p[3] * k, p[4] * k, p[5] * k

        surface.SetDrawColor(0, 0, 0, 200)
        surface.DrawRect(px - 1, py - 1, pw + 2, ph + 2)
        surface.SetDrawColor(limbColor(value))
        surface.DrawRect(px, py, pw, ph)
    end
end

local function shadowText(text, font, x, y, color, ax, ay)
    draw.SimpleText(text, font, x + 1, y + 1, SHADOW, ax or TEXT_ALIGN_LEFT, ay or TEXT_ALIGN_CENTER)
    draw.SimpleText(text, font, x, y, color or color_white, ax or TEXT_ALIGN_LEFT, ay or TEXT_ALIGN_CENTER)
end

local cardinals = {[0] = "С", [45] = "СВ", [90] = "В", [135] = "ЮВ", [180] = "Ю", [225] = "ЮЗ", [270] = "З", [315] = "СЗ"}

-- компасная лента сверху экрана
local function drawCompass(client, s)
    local bearing = (90 - client:EyeAngles().y) % 360
    local w, h = math.floor(ScrW() * 0.28), math.floor(26 * s)
    local cx, top = ScrW() / 2, math.floor(18 * s)
    local span = 120 -- градусов в ленте
    local perDeg = w / span

    surface.SetDrawColor(10, 12, 10, 120)
    surface.DrawRect(cx - w / 2, top, w, h)

    local first = math.ceil((bearing - span / 2) / 5) * 5

    for deg = first, bearing + span / 2, 5 do
        local x = cx + (deg - bearing) * perDeg
        local d = deg % 360
        local fade = 1 - math.abs(x - cx) / (w / 2)
        local big = d % 15 == 0

        surface.SetDrawColor(255, 255, 255, 190 * fade * (big and 1 or 0.55))
        surface.DrawRect(math.floor(x), top + h - (big and math.floor(9 * s) or math.floor(5 * s)), 1, big and math.floor(9 * s) or math.floor(5 * s))

        if (cardinals[d]) then
            draw.SimpleText(cardinals[d], "mrpHudSm", x, top + h * 0.38, Color(255, 255, 255, 255 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        elseif (d % 30 == 0) then
            draw.SimpleText(d, "mrpHudSm", x, top + h * 0.38, Color(255, 255, 255, 120 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end

    -- указатель и текущий азимут
    local ptr = math.floor(5 * s)
    draw.NoTexture()
    surface.SetDrawColor(225, 70, 55)
    surface.DrawPoly({{x = cx - ptr, y = top - ptr}, {x = cx + ptr, y = top - ptr}, {x = cx, y = top}})
    shadowText(string.format("%03d°", math.floor(bearing)), "mrpHudSm", cx, top + h + math.floor(9 * s), DIM, TEXT_ALIGN_CENTER)
end

local hpShown, dateText, dateNext = nil, "", 0

function PLUGIN:HUDPaint()
    local client = LocalPlayer()
    local character = client:GetCharacter()
    if (!character or !client:Alive() or IsValid(ix.gui.menu) or IsValid(ix.gui.mrpMenu)) then hpShown = nil return end

    -- шкала здоровья плавно догоняет значение при лечении
    local hpNow = client:Health() / math.max(client:GetMaxHealth(), 1)
    hpShown = math.Approach(hpShown or hpNow, hpNow, FrameTime() * 0.5)

    local s = hudScale()
    local side = M.sides[M.Side(client)]
    local accent = side and side.color or Color(200, 200, 200)
    local stamina = client:GetLocalVar("stm", 100) / 100
    local tired = client:GetLocalVar("mrpTired", false)
    local vest = character:GetInventory() and M.Equipped(character:GetInventory()).body

    drawCompass(client, s)

    local position = client:GetPos()
    local area = client.GetArea and client:GetArea()

    if (dateNext < CurTime()) then
        dateNext = CurTime() + 1
        dateText = os.date("%H:%M:%S  %d/%m/") .. (M.year or os.date("%Y"))
    end

    local callsign = character:GetCallsign()
    local who = {M.Short(character), character:GetRank()}
    if (callsign and callsign != "") then who[#who + 1] = '«' .. callsign .. '»' end

    local lineA = table.concat(who, "  ·  ")
    local lineB = string.format("%s  ·  %d:%d", (area and area != "") and area or "Местность",
        math.floor((position.x + 16384) / 1024), math.floor((position.y + 16384) / 1024))
    local lineC = character:GetPosition() .. "  ·  " .. dateText

    surface.SetFont("mrpHud")
    local pad, rowH = math.floor(14 * s), math.floor(18 * s)
    local figW, figH = math.floor(44 * s), math.floor(76 * s)
    local textW = math.max(surface.GetTextSize(lineA), surface.GetTextSize(lineB), surface.GetTextSize(lineC))
    local inner = math.max(figW + math.floor(250 * s), textW)
    local w = inner + pad * 2 + math.floor(6 * s)
    local h = pad * 2 + figH + math.floor(10 * s) + rowH * 3
    local x, y = math.floor(22 * s), ScrH() - h - math.floor(22 * s)

    cutPanel(x, y, w, h, math.floor(14 * s), PANEL_BG)
    surface.SetDrawColor(accent)
    surface.DrawRect(x, y + math.floor(14 * s), math.max(3, math.floor(4 * s)), h - math.floor(14 * s))
    surface.SetDrawColor(PANEL_EDGE)
    surface.DrawRect(x + w - 1, y, 1, h - math.floor(14 * s))

    local ix0, top = x + pad + math.floor(6 * s), y + pad

    -- силуэт с состоянием частей тела
    drawFigure(ix0, top, s, character, hpNow)

    local rx = ix0 + figW + math.floor(16 * s)
    local rw = inner - figW - math.floor(16 * s) - math.floor(14 * s)
    local right = ix0 + inner

    -- здоровье: крупное число и косая шкала
    local hpColor = hpNow > 0.5 and HP_OK or (hpNow > 0.25 and HP_MID or HP_LOW)
    local pulse = hpNow <= 0.25 and (0.6 + 0.4 * math.sin(CurTime() * 6)) or 1

    shadowText("HP", "mrpHudSm", rx, top + math.floor(10 * s), DIM)
    shadowText(tostring(math.max(0, math.ceil(client:Health()))), "mrpHudNum", right, top + math.floor(12 * s), color_white, TEXT_ALIGN_RIGHT)
    slantBar(rx, top + math.floor(26 * s), rw, math.floor(14 * s), hpShown,
        Color(hpColor.r, hpColor.g, hpColor.b, 255 * pulse), Color(255, 255, 255, 24), true)

    -- выносливость
    local stY = top + math.floor(48 * s)
    local stColor = tired and Color(STM_TIRED.r, STM_TIRED.g, STM_TIRED.b, 150 + 105 * math.abs(math.sin(CurTime() * 5))) or STM_COLOR

    shadowText("STM", "mrpHudSm", rx, stY - math.floor(3 * s), DIM)
    if (tired) then shadowText("УСТАЛ", "mrpHudSm", right, stY - math.floor(3 * s), HP_LOW, TEXT_ALIGN_RIGHT) end
    slantBar(rx, stY + math.floor(4 * s), rw, math.floor(8 * s), stamina, stColor, Color(255, 255, 255, 20))

    -- бронежилет: тонкая линия
    local arFraction = vest and math.Clamp(vest:GetData("dur", vest.durability) / vest.durability, 0, 1) or 0

    shadowText("ARM", "mrpHudSm", rx, top + figH - math.floor(12 * s), vest and DIM or Color(255, 255, 255, 50))
    slantBar(rx, top + figH - math.floor(5 * s), rw, math.floor(5 * s), arFraction, ARMOR_COLOR, Color(255, 255, 255, 16))

    -- разделитель и текст
    local ly = top + figH + math.floor(6 * s)
    surface.SetDrawColor(255, 255, 255, 30)
    surface.DrawRect(ix0, ly, inner, 1)

    shadowText(lineA, "mrpHud", ix0, ly + math.floor(12 * s), color_white)
    shadowText(lineB, "mrpHud", ix0, ly + math.floor(12 * s) + rowH, Color(255, 255, 255, 170))
    shadowText(lineC, "mrpHud", ix0, ly + math.floor(12 * s) + rowH * 2, Color(255, 255, 255, 170))
end

-- ===== Осмотр предмета: подсветка, выносная линия, панель =====
local function lookedItem()
    local client = LocalPlayer()
    if (!client:GetCharacter() or !client:Alive()) then return end

    local trace = client:GetEyeTrace()

    if (IsValid(trace.Entity) and trace.Entity:GetClass() == "ix_item"
        and trace.HitPos:DistToSqr(client:GetShootPos()) < M.useDistance ^ 2) then
        local item = trace.Entity:GetItemTable()
        if (item) then return trace.Entity, item end
    end
end

function PLUGIN:ShouldPopulateEntityInfo(entity)
    if (entity:GetClass() == "ix_item" or entity:IsPlayer()) then return false end
end

local markupCache = {}

function PLUGIN:HUDPaintBackground()

    local entity, item = lookedItem()
    if (!entity) then return end

    local w = math.min(720, ScrW() - 40)
    local description = item.GetDescription and item:GetDescription() or item.description
    markupCache[description] = markupCache[description]
        or markup.Parse("<font=ixSmallFont>" .. markup.Escape(description) .. "</font>", w - 24)

    local text = markupCache[description]
    local x, y = 40, ScrH() * 0.62
    local pos = entity:LocalToWorld(entity:OBBCenter()):ToScreen()

    surface.SetDrawColor(30, 130, 135)
    surface.DrawLine(x, y, pos.x + 60, pos.y)
    surface.DrawRect(pos.x + 54, pos.y - 6, 12, 12)
    surface.SetDrawColor(8, 72, 76, 240)
    surface.DrawRect(x, y, w, 40)
    draw.SimpleText(item.name, "ixGenericFont", x + 12, y + 20, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    surface.SetDrawColor(0, 0, 0, 215)
    surface.DrawRect(x, y + 40, w, text:GetHeight() + 20)
    text:Draw(x + 12, y + 50)
end

-- клавиши 1-9
function PLUGIN:PlayerButtonDown(client, button)
    if (!IsFirstTimePredicted() or button < KEY_0 or button > KEY_9 or vgui.CursorVisible()) then return end

    net.Start("mrpHotkey")
        net.WriteUInt(button == KEY_0 and 10 or button - KEY_1 + 1, 4) -- 0: аптечка
    net.SendToServer()
end

-- ===== Подбор предметов: подойти, зажать E =====
local holdStart, holdEntity, holdDone

local function drawArc(cx, cy, radius, thick, fraction)
    local steps = math.max(2, math.floor(48 * fraction))
    local poly = {}

    for i = 0, steps do
        local a = math.rad(-90 + 360 * fraction * i / steps)
        poly[#poly + 1] = {x = cx + math.cos(a) * radius, y = cy + math.sin(a) * radius}
    end

    for i = steps, 0, -1 do
        local a = math.rad(-90 + 360 * fraction * i / steps)
        poly[#poly + 1] = {x = cx + math.cos(a) * (radius - thick), y = cy + math.sin(a) * (radius - thick)}
    end

    draw.NoTexture()
    surface.DrawPoly(poly)
end

hook.Add("Think", "mrpPickupHold", function()
    local client = LocalPlayer()
    if (!IsValid(client) or !client:GetCharacter() or !client:Alive() or vgui.CursorVisible()) then
        holdStart, holdEntity = nil, nil
        return
    end

    local entity = lookedItem()

    if (!client:KeyDown(IN_USE) or !entity) then
        holdStart, holdEntity, holdDone = nil, nil, nil
        return
    end

    if (entity != holdEntity) then holdStart, holdEntity, holdDone = CurTime(), entity, nil end

    if (!holdDone and CurTime() - holdStart >= M.pickupTime) then
        holdDone = true

        net.Start("mrpPickup")
            net.WriteEntity(entity)
        net.SendToServer()
    end
end)

hook.Add("HUDPaint", "mrpPickupProgress", function()
    local entity = lookedItem()
    if (!entity) then return end

    local cx, cy = ScrW() / 2, ScrH() / 2 + 70
    local fraction = holdStart and math.Clamp((CurTime() - holdStart) / M.pickupTime, 0, 1) or 0

    draw.SimpleTextOutlined(fraction > 0 and "Подбираем..." or "Зажмите E, чтобы взять", "ixGenericFont", cx, cy - 34,
        color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1, color_black)

    surface.SetDrawColor(0, 0, 0, 170)
    drawArc(cx, cy, 20, 6, 1)

    if (fraction > 0) then
        surface.SetDrawColor(255, 255, 255, 255)
        drawArc(cx, cy, 20, 6, fraction)
    end
end)
