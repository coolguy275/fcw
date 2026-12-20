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

-- ===== Плашка игрока при наведении =====
surface.CreateFont("mrpName", {font = "Roboto", size = math.max(16, ScreenScale(6)), weight = 700, extended = true, antialias = true})
surface.CreateFont("mrpDesc", {font = "Roboto", size = math.max(13, ScreenScale(4.5)), weight = 500, extended = true, antialias = true})

local plate, plateAlpha, plateText, plateMarkup = nil, 0, nil, nil

hook.Add("HUDPaint", "mrpNameplate", function()
    local client = LocalPlayer()
    if (!client:GetCharacter() or !client:Alive() or vgui.CursorVisible()) then return end

    local target = client:GetEyeTrace().Entity
    local visible = IsValid(target) and target:IsPlayer() and target:Alive() and target:GetCharacter()
        and !target:GetNoDraw() and target:GetPos():DistToSqr(client:GetPos()) <= M.infoDistance ^ 2

    if (visible) then
        local description = tostring(target:GetCharacter():GetDescription() or "")

        if (plateText != description or !plateMarkup) then
            plateText = description
            plateMarkup = markup.Parse("<font=mrpDesc><color=225,230,222>" .. markup.Escape(description) .. "</color></font>",
                math.min(540, ScrW() * 0.46))
        end

        plate = {
            target = target,
            name = M.Knows(client, target) and M.FullName(target) or nil,
            text = plateMarkup
        }
    end

    plateAlpha = math.Approach(plateAlpha, visible and 1 or 0, FrameTime() * 5)
    if (plateAlpha <= 0 or !plate) then return end

    local s = math.Clamp(ScrH() / 1080, 0.8, 1.3)
    local x, y = ScrW() / 2, ScrH() * 0.60
    local nameHeight = 0

    surface.SetAlphaMultiplier(plateAlpha)

    if (plate.name) then
        surface.SetFont("mrpName")
        local nameWidth
        nameWidth, nameHeight = surface.GetTextSize(plate.name)
        local side = M.sides[M.Side(plate.target)]
        local accent = side and side.color or Color(174, 177, 160)
        local boxW, boxH = nameWidth + 26 * s, nameHeight + 10 * s
        local boxX, boxY = x - boxW / 2, y

        surface.SetDrawColor(9, 13, 12, 225)
        surface.DrawRect(boxX, boxY, boxW, boxH)
        surface.SetDrawColor(accent.r, accent.g, accent.b, 235)
        surface.DrawRect(boxX, boxY, math.max(2, 3 * s), boxH)
        surface.SetDrawColor(255, 255, 255, 24)
        surface.DrawOutlinedRect(boxX, boxY, boxW, boxH, 1)
        draw.SimpleText(plate.name, "mrpName", x, boxY + boxH / 2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        nameHeight = boxH
    end

    local textW, textH = plate.text:GetWidth(), plate.text:GetHeight()
    local dw, dh = math.min(textW + 22 * s, ScrW() * 0.5), textH + 12 * s
    local dy = y + nameHeight + 5 * s

    surface.SetDrawColor(9, 13, 12, 210)
    surface.DrawRect(x - dw / 2, dy, dw, dh)
    surface.SetDrawColor(255, 255, 255, 22)
    surface.DrawOutlinedRect(x - dw / 2, dy, dw, dh, 1)
    plate.text:Draw(x - textW / 2, dy + 6 * s, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, 255 * plateAlpha)
    surface.SetAlphaMultiplier(1)
end)

-- ===== HUD: компактная полевая панель и компас =====
function PLUGIN:ShouldHideBars()
    return true
end

-- Масштаб остаётся умеренным на 720p и не раздувает элементы на 4K.
local function hudScale()
    return math.Clamp(ScrH() / 1080, 0.8, 1.3)
end

local function createHudFonts()
    local s = hudScale()
    surface.CreateFont("mrpHud", {font = "Roboto", size = math.max(12, math.floor(15 * s + 0.5)), weight = 600, extended = true, antialias = true})
    surface.CreateFont("mrpHudSm", {font = "Roboto", size = math.max(10, math.floor(11 * s + 0.5)), weight = 500, extended = true, antialias = true})
    surface.CreateFont("mrpHudNum", {font = "Roboto", size = math.max(19, math.floor(24 * s + 0.5)), weight = 800, extended = true, antialias = true})
    surface.CreateFont("mrpHudLabel", {font = "Roboto", size = math.max(8, math.floor(9 * s + 0.5)), weight = 700, extended = true, antialias = true})
end

createHudFonts()
hook.Add("OnScreenSizeChanged", "mrpHudFonts", createHudFonts)

local HUD_BG = Color(9, 13, 12, 218)
local HUD_INNER = Color(16, 20, 18, 220)
local HUD_TEXT = Color(231, 234, 224)
local HUD_MUTED = Color(151, 160, 151)
local HUD_HAIRLINE = Color(255, 255, 255, 25)
local HUD_ACCENT = Color(205, 174, 111)
local HP_OK = Color(166, 188, 143)
local HP_MID = Color(213, 170, 91)
local HP_LOW = Color(204, 91, 77)
local STM_COLOR = Color(195, 183, 137)
local ARMOR_COLOR = Color(141, 171, 177)
local HUD_SHADOW = Color(0, 0, 0, 190)

local function hudText(text, font, x, y, color, ax, ay)
    draw.SimpleText(text, font, x + 1, y + 1, HUD_SHADOW, ax or TEXT_ALIGN_LEFT, ay or TEXT_ALIGN_CENTER)
    draw.SimpleText(text, font, x, y, color or HUD_TEXT, ax or TEXT_ALIGN_LEFT, ay or TEXT_ALIGN_CENTER)
end

-- Обрезаем длинные пользовательские строки по реальной ширине шрифта, а не по числу символов.
local function fitHudText(text, font, maxWidth)
    text = tostring(text or "")
    surface.SetFont(font)
    if (surface.GetTextSize(text) <= maxWidth) then return text end

    local suffix = "…"
    local length = utf8.len(text) or #text
    while (length > 0) do
        length = length - 1
        text = utf8.sub(text, 1, length)
        if (surface.GetTextSize(text .. suffix) <= maxWidth) then return text .. suffix end
    end

    return suffix
end

local function hudBar(x, y, w, h, fraction, color, pulse)
    fraction = math.Clamp(tonumber(fraction) or 0, 0, 1)
    surface.SetDrawColor(255, 255, 255, 25)
    surface.DrawRect(x, y, w, h)

    if (fraction > 0) then
        surface.SetDrawColor(color.r, color.g, color.b, (color.a or 255) * (pulse or 1))
        surface.DrawRect(x, y, math.max(1, math.floor(w * fraction)), h)
    end

    -- Тихие деления помогают оценить остаток, не превращая шкалу в декор.
    surface.SetDrawColor(9, 13, 12, 145)
    for i = 1, 3 do
        local tx = x + math.floor(w * i / 4)
        surface.DrawRect(tx, y, math.max(1, math.floor(h * 0.35)), h)
    end
end

local function limbColor(value)
    if (value >= 70) then return Color(174, 188, 171, 235) end
    if (value >= 30) then return Color(215, 170, 88, 245) end
    return Color(204, 85, 72, 250)
end

-- Упрощённая схема травм: нейтральное состояние по умолчанию, цвет меняется только при повреждении.
local function drawFigure(x, y, k, character, hpNow)
    local parts = {
        {"head", 15, 0, 14, 14}, {"torso", 11, 16, 22, 28},
        {"larm", 1, 16, 8, 27}, {"rarm", 35, 16, 8, 27},
        {"lleg", 11, 46, 10, 30}, {"rleg", 23, 46, 10, 30}
    }

    for _, part in ipairs(parts) do
        local value = part[1] == "torso" and hpNow * 100 or M.Limb(character, part[1])
        local px, py = x + part[2] * k, y + part[3] * k
        local pw, ph = part[4] * k, part[5] * k

        surface.SetDrawColor(0, 0, 0, 190)
        surface.DrawRect(px - 1, py - 1, pw + 2, ph + 2)
        surface.SetDrawColor(limbColor(value))
        surface.DrawRect(px, py, pw, ph)
    end
end

local cardinals = {[0] = "С", [45] = "СВ", [90] = "В", [135] = "ЮВ", [180] = "Ю", [225] = "ЮЗ", [270] = "З", [315] = "СЗ"}

local function drawCompass(client, s)
    local bearing = (90 - client:EyeAngles().y) % 360
    local w = math.Clamp(ScrW() * 0.24, 280 * s, 400 * s)
    local h = math.floor(25 * s)
    local cx, top = ScrW() / 2, math.floor(16 * s)
    local span = 100
    local perDeg = w / span
    local x0 = cx - w / 2

    surface.SetDrawColor(9, 13, 12, 175)
    surface.DrawRect(x0, top, w, h)
    surface.SetDrawColor(255, 255, 255, 24)
    surface.DrawOutlinedRect(x0, top, w, h, 1)

    local first = math.ceil((bearing - span / 2) / 5) * 5
    for deg = first, bearing + span / 2, 5 do
        local x = cx + (deg - bearing) * perDeg
        local d = deg % 360
        local fade = math.Clamp(1 - math.abs(x - cx) / (w / 2), 0, 1)
        local major = d % 15 == 0
        local tickH = major and math.floor(8 * s) or math.floor(4 * s)

        surface.SetDrawColor(221, 225, 214, 175 * fade * (major and 1 or 0.6))
        surface.DrawRect(math.floor(x), top + h - tickH, math.max(1, math.floor(s)), tickH)

        if (cardinals[d]) then
            draw.SimpleText(cardinals[d], "mrpHudSm", x, top + h * 0.35, Color(231, 234, 224, 250 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        elseif (d % 30 == 0) then
            draw.SimpleText(d, "mrpHudLabel", x, top + h * 0.35, Color(190, 197, 187, 190 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end

    -- Один неподвижный указатель задаёт центр чтения компаса.
    local ptr = math.max(3, math.floor(4 * s))
    draw.NoTexture()
    surface.SetDrawColor(HUD_ACCENT)
    surface.DrawPoly({{x = cx - ptr, y = top - 1}, {x = cx + ptr, y = top - 1}, {x = cx, y = top + ptr}})

    hudText(string.format("%03d°", math.floor(bearing)), "mrpHudLabel", cx, top + h + 8 * s, HUD_ACCENT, TEXT_ALIGN_CENTER)
end

local hpShown, dateText, dateNext = nil, "", 0

function PLUGIN:HUDPaint()
    local client = LocalPlayer()
    local character = client:GetCharacter()
    if (!character or !client:Alive() or IsValid(ix.gui.menu) or IsValid(ix.gui.mrpMenu)) then
        hpShown = nil
        return
    end

    local hpNow = math.Clamp(client:Health() / math.max(client:GetMaxHealth(), 1), 0, 1)
    -- Урон показывается сразу, лечение — с коротким плавным заполнением.
    if (!hpShown or hpNow < hpShown) then
        hpShown = hpNow
    else
        hpShown = math.Approach(hpShown, hpNow, FrameTime() * 0.65)
    end

    local s = hudScale()
    local side = M.sides[M.Side(client)]
    local factionColor = side and side.color or Color(184, 187, 174)
    local stamina = math.Clamp((client:GetLocalVar("stm", 100) or 100) / 100, 0, 1)
    local tired = client:GetLocalVar("mrpTired", false)
    local inventory = character:GetInventory()
    local vest = inventory and M.Equipped(inventory).body

    drawCompass(client, s)

    local position = client:GetPos()
    local area = client.GetArea and client:GetArea()
    if (!area or area == "") then area = "Местность" end

    if (dateNext < CurTime()) then
        dateNext = CurTime() + 1
        dateText = os.date("%H:%M  %d/%m") .. " · " .. tostring(M.year or os.date("%Y"))
    end

    local shortName = tostring(M.Short(character) or "Боец")
    local rank = tostring(character:GetRank() or "Без звания")
    local duty = tostring(character:GetPosition() or "Стрелок")
    local callsign = tostring(character:GetCallsign() or "")
    local grid = string.format("GRID %d:%d", math.floor((position.x + 16384) / 1024), math.floor((position.y + 16384) / 1024))
    local roleLine = rank .. "  ·  " .. duty
    shortName = fitHudText(shortName, "mrpHud", math.max(90, ScrW() * 0.15))
    roleLine = fitHudText(roleLine, "mrpHudSm", ScrW() * 0.25)
    area = fitHudText(area, "mrpHudLabel", math.min(250 * s, ScrW() * 0.32))
    callsign = fitHudText(callsign, "mrpHudLabel", math.min(110 * s, ScrW() * 0.14))

    local w = math.min(math.max(350 * s, 280), ScrW() * 0.43)
    local h = math.floor(176 * s)
    local x = math.floor(22 * s)
    local y = ScrH() - h - math.floor(22 * s)

    surface.SetDrawColor(HUD_BG)
    surface.DrawRect(x, y, w, h)
    surface.SetDrawColor(HUD_HAIRLINE)
    surface.DrawOutlinedRect(x, y, w, h, 1)

    -- Акцент фракции остаётся узким маркером, а не заливкой всей карточки.
    surface.SetDrawColor(factionColor.r, factionColor.g, factionColor.b, 230)
    surface.DrawRect(x, y, math.max(2, math.floor(3 * s)), h)
    surface.SetDrawColor(HUD_INNER)
    surface.DrawRect(x + 4 * s, y + 4 * s, w - 8 * s, 46 * s)

    local left = x + 14 * s
    local right = x + w - 14 * s
    hudText(shortName, "mrpHud", left, y + 15 * s, HUD_TEXT)

    if (callsign != "") then
        hudText("ПОЗЫВНОЙ  " .. callsign, "mrpHudLabel", right, y + 15 * s, HUD_ACCENT, TEXT_ALIGN_RIGHT)
    end

    hudText(roleLine, "mrpHudSm", left, y + 33 * s, HUD_MUTED)
    hudText(area .. "  /  " .. grid, "mrpHudLabel", left, y + 47 * s, HUD_MUTED)

    surface.SetDrawColor(HUD_HAIRLINE)
    surface.DrawRect(left, y + 56 * s, w - 28 * s, 1)

    -- Силуэт — вспомогательная информация. Шкалы справа читаются первыми.
    drawFigure(left + 1 * s, y + 68 * s, 0.62 * s, character, hpNow)

    local rx = x + 62 * s
    local rw = w - 78 * s
    local rows = {
        {label = "ЗДОРОВЬЕ", value = string.format("%d / %d", math.max(0, math.ceil(client:Health())), math.max(1, client:GetMaxHealth())),
            fraction = hpShown, color = hpNow > 0.6 and HP_OK or (hpNow > 0.25 and HP_MID or HP_LOW), pulse = hpNow <= 0.25 and (0.78 + 0.22 * math.sin(CurTime() * 4)) or 1},
        {label = tired and "ИСТОЩЕНИЕ" or "ВЫНОСЛИВОСТЬ", value = string.format("%d%%", math.floor(stamina * 100 + 0.5)),
            fraction = stamina, color = tired and HP_LOW or STM_COLOR, pulse = tired and (0.78 + 0.22 * math.sin(CurTime() * 3)) or 1}
    }

    local armorDurability = vest and tonumber(vest.durability) or 0
    local armorCurrent = vest and tonumber(vest:GetData("dur", armorDurability)) or 0
    local armorFraction = armorDurability > 0 and math.Clamp(armorCurrent / armorDurability, 0, 1) or 0
    rows[3] = {label = "БРОНЯ", value = vest and (tostring(math.floor(armorFraction * 100 + 0.5)) .. "%") or "НЕТ",
        fraction = armorFraction, color = vest and ARMOR_COLOR or HUD_MUTED, pulse = 1}

    for i, row in ipairs(rows) do
        local ry = y + (61 + (i - 1) * 24) * s
        hudText(row.label, "mrpHudLabel", rx, ry, row.label == "ИСТОЩЕНИЕ" and HP_LOW or HUD_MUTED)
        hudText(row.value, "mrpHudSm", rx + rw, ry, HUD_TEXT, TEXT_ALIGN_RIGHT)
        hudBar(rx, ry + 10 * s, rw, math.max(3, math.floor(5 * s)), row.fraction, row.color, row.pulse)
    end

    surface.SetDrawColor(HUD_HAIRLINE)
    surface.DrawRect(left, y + 143 * s, w - 28 * s, 1)
    hudText(dateText, "mrpHudLabel", right, y + 158 * s, HUD_MUTED, TEXT_ALIGN_RIGHT)
end

-- ===== Осмотр предмета: подсветка, выносная линия, панель =====-- ===== Осмотр предмета: подсветка, выносная линия, панель =====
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

    local description = tostring((item.GetDescription and item:GetDescription()) or item.description or "")
    local w = math.min(430 * hudScale(), ScrW() - 48)
    markupCache[description] = markupCache[description]
        or markup.Parse("<font=mrpHudSm><color=218,224,214>" .. markup.Escape(description) .. "</color></font>", math.max(160, w - 24))

    local text = markupCache[description]
    local x, y = 24, ScrH() * 0.62
    local pos = entity:LocalToWorld(entity:OBBCenter()):ToScreen()
    local s = hudScale()
    local headerH = math.floor(34 * s)
    local bodyH = text:GetHeight() + math.floor(18 * s)

    surface.SetDrawColor(HUD_ACCENT)
    surface.DrawLine(x + w, y + headerH / 2, pos.x + 60, pos.y)
    surface.DrawRect(pos.x + 55, pos.y - 5, 10, 10)

    surface.SetDrawColor(HUD_BG)
    surface.DrawRect(x, y, w, headerH)
    surface.SetDrawColor(HUD_ACCENT)
    surface.DrawRect(x, y, math.max(2, math.floor(3 * s)), headerH)
    surface.SetDrawColor(HUD_HAIRLINE)
    surface.DrawOutlinedRect(x, y, w, headerH + bodyH, 1)

    hudText(item.name or "Предмет", "mrpHud", x + 13 * s, y + headerH / 2, HUD_TEXT)
    surface.SetDrawColor(12, 16, 15, 235)
    surface.DrawRect(x, y + headerH, w, bodyH)
    text:Draw(x + 12 * s, y + headerH + 8 * s)
end

-- клавиши 1-9-- клавиши 1-9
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

    local s = hudScale()
    local cx, cy = ScrW() / 2, ScrH() / 2 + 70 * s
    local fraction = holdStart and math.Clamp((CurTime() - holdStart) / M.pickupTime, 0, 1) or 0
    local label = fraction > 0 and "ПОДБОР ПРЕДМЕТА" or "ЗАЖМИТЕ E  ·  ПОДОБРАТЬ"
    local boxW, boxH = 246 * s, 54 * s

    surface.SetDrawColor(9, 13, 12, 190)
    surface.DrawRect(cx - boxW / 2, cy - boxH / 2, boxW, boxH)
    surface.SetDrawColor(HUD_HAIRLINE)
    surface.DrawOutlinedRect(cx - boxW / 2, cy - boxH / 2, boxW, boxH, 1)

    hudText(label, "mrpHudLabel", cx, cy - 13 * s, HUD_TEXT, TEXT_ALIGN_CENTER)

    draw.NoTexture()
    surface.SetDrawColor(255, 255, 255, 30)
    drawArc(cx, cy + 10 * s, 10 * s, 3 * s, 1)

    if (fraction > 0) then
        surface.SetDrawColor(HUD_ACCENT)
        drawArc(cx, cy + 10 * s, 10 * s, 3 * s, fraction)
    end

    if (fraction > 0) then
        hudText(string.format("%d%%", math.floor(fraction * 100)), "mrpHudLabel",
            cx + 20 * s, cy + 10 * s, HUD_ACCENT)
    end
end)
