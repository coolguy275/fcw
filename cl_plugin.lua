if (SERVER) then return end

local PLUGIN = PLUGIN
local M = ix.mrp
local HUD_FONT_FAMILY = "Roboto"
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
surface.CreateFont("mrpName", {font = HUD_FONT_FAMILY, size = math.max(16, ScreenScale(6)), weight = 700, extended = true, antialias = true})
surface.CreateFont("mrpDesc", {font = HUD_FONT_FAMILY, size = math.max(13, ScreenScale(4.5)), weight = 500, extended = true, antialias = true})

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

-- ===== HUD: minimalist tactical overlay =====
function PLUGIN:ShouldHideBars()
    return true
end

-- The reference is 1376x768; scale proportionally but cap growth on large displays.
local function hudScale()
    return math.Clamp(ScrH() / 768, 0.8, 1.35)
end

local function createHudFonts()
    local s = hudScale()
    surface.CreateFont("mrpHudId", {font = HUD_FONT_FAMILY, size = math.max(14, math.floor(17 * s + 0.5)), weight = 500, extended = true, antialias = true})
    surface.CreateFont("mrpHudRank", {font = HUD_FONT_FAMILY, size = math.max(10, math.floor(11 * s + 0.5)), weight = 500, extended = true, antialias = true})
    surface.CreateFont("mrpHudLabel", {font = HUD_FONT_FAMILY, size = math.max(10, math.floor(12 * s + 0.5)), weight = 500, extended = true, antialias = true})
    surface.CreateFont("mrpHudPrompt", {font = HUD_FONT_FAMILY, size = math.max(11, math.floor(12 * s + 0.5)), weight = 500, extended = true, antialias = true})
    surface.CreateFont("mrpHudAmmo", {font = HUD_FONT_FAMILY, size = math.max(22, math.floor(30 * s + 0.5)), weight = 700, extended = true, antialias = true})
    surface.CreateFont("mrpHudReserve", {font = HUD_FONT_FAMILY, size = math.max(14, math.floor(19 * s + 0.5)), weight = 500, extended = true, antialias = true})
end

createHudFonts()
hook.Add("OnScreenSizeChanged", "mrpHudFonts", createHudFonts)

local HUD_TEXT = Color(239, 239, 231)
local HUD_MUTED = Color(195, 197, 190)
local HUD_BG = Color(10, 12, 12, 105)
local HUD_EDGE = Color(255, 255, 255, 36)
-- Штатные Source-градиенты: gradient-r даёт плотный край слева и fade вправо,
-- gradient-l — плотный край справа и fade влево. Материалы создаются один раз.
local HUD_GRADIENT_R = Material("vgui/gradient-r")
local HUD_GRADIENT_L = Material("vgui/gradient-l")
local HUD_FADE_COLOR = Color(4, 6, 7)

local function drawHudFadeRight(x, y, w, h, color, alpha)
    surface.SetMaterial(HUD_GRADIENT_R)
    surface.SetDrawColor(color.r, color.g, color.b, alpha)
    surface.DrawTexturedRect(x, y, w, h)
end

local function drawHudFadeLeft(x, y, w, h, color, alpha)
    surface.SetMaterial(HUD_GRADIENT_L)
    surface.SetDrawColor(color.r, color.g, color.b, alpha)
    surface.DrawTexturedRect(x, y, w, h)
end

-- Один градиент на зону: встречное наложение двух материалов создавало тёмную полосу
-- в области пересечения. Все координаты передаются в экранных пикселях и ограничены блоком.
local function drawHudFadeBand(x, y, w, h, color, alpha)
    if (w <= 0 or h <= 0) then return end
    drawHudFadeRight(x, y, w, h, color, alpha)
end
local HEALTH_COLOR = Color(83, 171, 101)
local HEALTH_WARN = Color(207, 170, 75)
local HEALTH_LOW = Color(196, 83, 70)
local STAMINA_COLOR = Color(210, 192, 92)
local HUD_SHADOW = Color(0, 0, 0, 190)

local function hudText(text, font, x, y, color, ax, ay)
    draw.SimpleText(text, font, x + 1, y + 1, HUD_SHADOW, ax or TEXT_ALIGN_LEFT, ay or TEXT_ALIGN_CENTER)
    draw.SimpleText(text, font, x, y, color or HUD_TEXT, ax or TEXT_ALIGN_LEFT, ay or TEXT_ALIGN_CENTER)
end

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

-- Thin unframed bars, matching the reference's low visual weight.
local function hudBar(x, y, w, h, fraction, color)
    fraction = math.Clamp(tonumber(fraction) or 0, 0, 1)
    surface.SetDrawColor(0, 0, 0, 125)
    surface.DrawRect(x, y, w, h)

    if (fraction > 0) then
        surface.SetDrawColor(color)
        surface.DrawRect(x, y, math.max(1, math.floor(w * fraction)), h)
    end
end

local cardinals = {[0] = "С", [45] = "СВ", [90] = "В", [135] = "ЮВ", [180] = "Ю", [225] = "ЮЗ", [270] = "З", [315] = "СЗ"}

local function drawCompass(client, s)
    local bearing = (90 - client:EyeAngles().y) % 360
    local width = math.Clamp(ScrW() * 0.30, 300 * s, 430 * s)
    local center = ScrW() / 2
    local lineY = math.floor(43 * s)
    local topY = math.floor(26 * s)
    local span = 120
    local perDegree = width / span
    local left = center - width / 2

    -- Контрастная, но тонкая линия и единая тень читаются на небе и в тёмных сценах.
    surface.SetDrawColor(0, 0, 0, 205)
    surface.DrawLine(left, lineY + 1, left + width, lineY + 1)
    surface.SetDrawColor(239, 239, 231, 205)
    surface.DrawLine(left, lineY, left + width, lineY)

    local first = math.ceil((bearing - span / 2) / 5) * 5
    for degree = first, bearing + span / 2, 5 do
        local x = center + (degree - bearing) * perDegree
        local d = degree % 360
        local fade = math.Clamp(1 - math.abs(x - center) / (width / 2), 0.2, 1)
        local major = d % 15 == 0
        local tickHeight = major and math.floor(6 * s) or math.floor(3 * s)

        surface.SetDrawColor(0, 0, 0, 205 * fade)
        surface.DrawLine(math.floor(x) + 1, lineY + 1, math.floor(x) + 1, lineY + tickHeight + 1)
        surface.SetDrawColor(239, 239, 231, 225 * fade)
        surface.DrawLine(math.floor(x), lineY, math.floor(x), lineY + tickHeight)

        if (cardinals[d]) then
            -- То же семейство и характер тени, что у остальных подписей HUD.
            hudText(cardinals[d], "mrpHudLabel", x, topY,
                Color(250, 250, 244, 255 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end

    local bearingRounded = math.floor(bearing + 0.5) % 360
    local nearest = math.floor((bearingRounded + 22.5) / 45) * 45 % 360
    local direction = cardinals[nearest] or "N"
    local bearingText = string.format("%s %03d°", direction, bearingRounded)
    hudText(bearingText, "mrpHudLabel", center, math.floor(58 * s), HUD_TEXT, TEXT_ALIGN_CENTER)
end

local rankLabels = {
    ["Рядовой"] = "РЯДОВОЙ",
    ["Ефрейтор"] = "ЕФРЕЙТОР",
    ["Младший сержант"] = "МЛ. СЕРЖАНТ",
    ["Сержант"] = "СЕРЖАНТ",
    ["Старший сержант"] = "СТ. СЕРЖАНТ",
    ["Старшина"] = "СТАРШИНА",
    ["Прапорщик"] = "ПРАПОРЩИК",
    ["Лейтенант"] = "ЛЕЙТЕНАНТ",
    ["Старший лейтенант"] = "СТ. ЛЕЙТЕНАНТ",
    ["Капитан"] = "КАПИТАН",
    ["Майор"] = "МАЙОР",
    ["Подполковник"] = "ПОДПОЛКОВНИК",
    ["Полковник"] = "ПОЛКОВНИК",
    ["Private"] = "РЯДОВОЙ",
    ["Private First Class"] = "ЕФРЕЙТОР",
    ["Corporal"] = "ЕФРЕЙТОР",
    ["Junior Sergeant"] = "МЛ. СЕРЖАНТ",
    ["Sergeant"] = "СЕРЖАНТ",
    ["Senior Sergeant"] = "СТ. СЕРЖАНТ",
    ["First Sergeant"] = "СТАРШИНА",
    ["Warrant Officer"] = "ПРАПОРЩИК",
    ["Lieutenant"] = "ЛЕЙТЕНАНТ",
    ["Senior Lieutenant"] = "СТ. ЛЕЙТЕНАНТ",
    ["Captain"] = "КАПИТАН",
    ["Major"] = "МАЙОР",
    ["Lieutenant Colonel"] = "ПОДПОЛКОВНИК",
    ["Colonel"] = "ПОЛКОВНИК"
}

local function drawIdentity(client, character, s)
    local callsign = tostring(character:GetCallsign() or "")
    local name = callsign != "" and callsign or tostring(M.Short(character) or "БОЕЦ")
    name = name:utf8upper()
    local rank = tostring(character:GetRank() or "")
    local rankLabel = rankLabels[rank] or (rank:find("%a") and "ЗВАНИЕ" or rank:utf8upper())
    local x = math.floor(ScrW() * 0.026)
    local y = math.floor(ScrH() * 0.146)
    local w = math.min(190 * s, ScrW() * 0.22)
    local h = math.floor(47 * s)

    name = fitHudText(name, "mrpHudId", w - 12 * s)
    rankLabel = fitHudText(rankLabel, "mrpHudRank", w - 12 * s)

    -- Только мягкая градиентная подложка; сплошной прямоугольной заливки нет.
    drawHudFadeBand(x, y, w, h, HUD_FADE_COLOR, 228)

    hudText(name, "mrpHudId", x + 7 * s, y + 5 * s, HUD_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    hudText(rankLabel, "mrpHudRank", x + 7 * s, y + 27 * s, HUD_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
end

-- Оригинальная скошенная метка приседания; внешние изображения и лицензируемые ассеты не используются.
local crouchAnim = {client = nil, progress = 0}

local function drawPolyOutline(vertices)
    local count = #vertices
    for i = 1, count do
        local a = vertices[i]
        local b = vertices[(i % count) + 1]
        surface.DrawLine(a.x, a.y, b.x, b.y)
    end
end

local function updateCrouchIconAnimation(client, hudEnabled)
    local dt = math.Clamp(FrameTime(), 0, 0.1)

    -- Не переносим степень анимации со старого LocalPlayer на нового.
    if (crouchAnim.client != client) then
        crouchAnim.client = client
        crouchAnim.progress = 0
    end

    -- Если HUD недоступен, немедленно очищаем состояние: его не надо дорисовывать после смерти/меню.
    if (!hudEnabled or !IsValid(client)) then
        crouchAnim.progress = 0
        return
    end

    -- Вставание анимируется плавно; появление начинается только при фактическом приседании.
    local target = client:Crouching() and 1 or 0
    local speed = target > crouchAnim.progress and 9 or 12
    crouchAnim.progress = math.Approach(crouchAnim.progress, target, dt * speed)

    if (target == 0 and crouchAnim.progress < 0.01) then
        crouchAnim.progress = 0
    end
end

local function drawCrouchIcon(client, x, y, s)
    if (crouchAnim.client != client) then return end

    local p = crouchAnim.progress
    if (p <= 0.01) then return end

    local barW = math.floor((10 + 6 * p) * s)
    local barH = math.max(2, math.floor(4 * s))
    local bx = math.floor(x + (18 * s - barW) * 0.5)
    local by = math.floor(y + 10 * s)
    local bevel = math.max(1, math.floor(1.5 * s))
    -- Convex, clockwise trapezoid: a compact slanted plate with no concave polygon edges.
    local vertices = {
        {x = bx + bevel, y = by},
        {x = bx + barW, y = by},
        {x = bx + barW - bevel, y = by + barH},
        {x = bx, y = by + barH}
    }

    draw.NoTexture()
    surface.SetDrawColor(HUD_TEXT.r, HUD_TEXT.g, HUD_TEXT.b, math.floor(235 * p))
    surface.DrawPoly(vertices)
    surface.SetDrawColor(20, 22, 20, math.floor(220 * p))
    drawPolyOutline(vertices)
end

local displayedStamina

local function drawStatus(client, s)
    local hp = math.Clamp(client:Health() / math.max(client:GetMaxHealth(), 1), 0, 1)
    local stamina = math.Clamp((client:GetLocalVar("stm", 100) or 100) / 100, 0, 1)
    local tired = client:GetLocalVar("mrpTired", false)

    -- Сглаживается только отрисовка: серверное значение и игровая механика не меняются.
    if (displayedStamina == nil) then
        displayedStamina = stamina
    else
        local tau = stamina < displayedStamina and 0.12 or 0.16
        local blend = 1 - math.exp(-math.max(FrameTime(), 0) / tau)
        displayedStamina = Lerp(blend, displayedStamina, stamina)
        displayedStamina = math.Clamp(displayedStamina, 0, 1)
    end

    local x = math.floor(ScrW() * 0.027)
    local width = math.min(ScrW() * 0.152, 208 * s)
    local barH = math.max(4, math.floor(5 * s))
    local healthY = ScrH() - math.floor(94 * s)
    local staminaY = ScrH() - math.floor(65 * s)
    local crouchY = ScrH() - math.floor(31 * s)
    local healthColor = hp > 0.55 and HEALTH_COLOR or (hp > 0.25 and HEALTH_WARN or HEALTH_LOW)

    -- Подложка только градиентная: помогает читать подписи и шкалы, не образуя карточку.
    local panelY = healthY - 4 * s
    local panelH = (staminaY - healthY) + 28 * s
    -- Небольшой нижний запас: примерно 4*s пикселя ниже нижней шкалы, без пустой полосы.
    drawHudFadeBand(x - 5 * s, panelY, width + 14 * s, panelH, HUD_FADE_COLOR, 210)

    hudText("ЗДОРОВЬЕ", "mrpHudLabel", x, healthY, HUD_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    hudBar(x, healthY + 15 * s, width, barH, hp, healthColor)

    hudText("ВЫНОСЛИВОСТЬ", "mrpHudLabel", x, staminaY, HUD_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    hudBar(x, staminaY + 15 * s, width, barH, displayedStamina, tired and HEALTH_WARN or STAMINA_COLOR)

    -- Метка получает текущий прогресс анимации; обновление работает и когда HUD не рисуется.
    drawCrouchIcon(client, x + 2 * s, crouchY + 1 * s, s)
end

-- Единое условие доступности кастомного счётчика используется и в HUDPaint, и в HUDShouldDraw.
-- Так штатный HUD скрывается только когда наш собственный блок действительно будет нарисован.
local function customAmmoData(client)
    if (!IsValid(client) or !client:Alive() or !client:GetCharacter()) then return end
    if (IsValid(ix.gui.menu) or IsValid(ix.gui.mrpMenu)) then return end

    local weapon = client:GetActiveWeapon()
    if (!IsValid(weapon)) then return end

    local clip = weapon:Clip1()
    if (clip == nil or clip < 0) then return end

    local ammoType = weapon:GetPrimaryAmmoType()
    local reserve = ammoType and ammoType >= 0 and client:GetAmmoCount(ammoType) or 0
    return weapon, clip, reserve
end

local function drawAmmo(client, s)
    local weapon, clip, reserve = customAmmoData(client)
    if (!weapon) then return end
    local clipText = tostring(math.max(0, clip))
    local reserveText = "/" .. tostring(math.max(0, reserve))
    local automatic = weapon.Primary and weapon.Primary.Automatic
    local mode
    if (automatic != nil) then mode = automatic and "АВТО" or "ОДИНОЧНЫЙ" end
    local right = math.floor(ScrW() * 0.974)
    local baseline = ScrH() - math.floor(42 * s)
    local iconW = math.floor(24 * s)

    surface.SetFont("mrpHudAmmo")
    local clipW = surface.GetTextSize(clipText)
    surface.SetFont("mrpHudReserve")
    local reserveW = surface.GetTextSize(reserveText)
    local groupRight = right - iconW - 7 * s
    local startX = groupRight - clipW - reserveW - 2 * s

    -- Компактная подложка за числами и режимом огня, затухающая влево.
    local fadeX = math.max(0, startX - 20 * s)
    local fadeY = baseline - 33 * s
    local fadeW = right - fadeX
    local fadeH = 60 * s
    drawHudFadeLeft(fadeX, fadeY, fadeW, fadeH, HUD_FADE_COLOR, 225)

    hudText(clipText, "mrpHudAmmo", startX, baseline, HUD_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
    hudText(reserveText, "mrpHudReserve", startX + clipW + 2 * s, baseline, HUD_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)

    -- Оригинальная одиночная пиктограмма: светлый наконечник, приглушённая гильза и короткая риска основания.
    local iconX = right - iconW
    local iconTop = baseline - 23 * s

    local function drawSingleAmmoIcon(x, topY, w, h, scale, fillColor)
        local cx = x + w * 0.5
        local tipY = topY + h * 0.08
        local caseTop = topY + h * 0.34
        local caseBot = topY + h * 0.92
        local halfW = math.min(w * 0.34, math.max(2.5, 3.6 * scale))
        local bulletHalf = halfW * 0.85

        -- Отдельные выпуклые полигоны образуют вертикальный патрон в пределах текущей области иконки.
        local casePoly = {
            {x = cx - halfW, y = caseTop},
            {x = cx + halfW, y = caseTop},
            {x = cx + halfW, y = caseBot},
            {x = cx - halfW, y = caseBot}
        }
        local bulletPoly = {
            {x = cx, y = tipY},
            {x = cx + bulletHalf, y = caseTop},
            {x = cx - bulletHalf, y = caseTop}
        }

        local inset = math.min(math.max(1, 1.1 * scale), halfW * 0.45)
        local innerHalfW = halfW - inset
        local innerCase = {
            {x = cx - innerHalfW, y = caseTop + inset},
            {x = cx + innerHalfW, y = caseTop + inset},
            {x = cx + innerHalfW, y = caseBot - inset},
            {x = cx - innerHalfW, y = caseBot - inset}
        }

        local innerBulletTip = tipY + inset
        local innerBulletBase = caseTop - inset * 0.55
        local innerBulletRatio = (innerBulletBase - innerBulletTip) / (caseTop - tipY)
        local innerBulletHalf = math.max(0.65, bulletHalf * innerBulletRatio - 0.15 * scale)
        local innerBullet = {
            {x = cx, y = innerBulletTip},
            {x = cx + innerBulletHalf, y = innerBulletBase},
            {x = cx - innerBulletHalf, y = innerBulletBase}
        }

        draw.NoTexture()
        surface.SetDrawColor(18, 20, 18, 225)
        surface.DrawPoly(casePoly)
        surface.DrawPoly(bulletPoly)

        surface.SetDrawColor(HUD_MUTED.r, HUD_MUTED.g, HUD_MUTED.b, 245)
        surface.DrawPoly(innerCase)
        surface.SetDrawColor(fillColor.r, fillColor.g, fillColor.b, 255)
        surface.DrawPoly(innerBullet)

        -- Короткая поперечная риска отделяет донце гильзы; внешний контур остаётся тёмным.
        surface.SetDrawColor(18, 20, 18, 225)
        local rimY = caseBot - math.max(1.5, 2.2 * scale)
        surface.DrawLine(cx - halfW + inset, rimY, cx + halfW - inset, rimY)
        drawPolyOutline(casePoly)
        drawPolyOutline(bulletPoly)
    end

    local iconH = 22 * s
    drawSingleAmmoIcon(iconX, iconTop + 1 * s, iconW, iconH, s, HUD_TEXT)

    if (mode) then
        mode = fitHudText(mode, "mrpHudRank", math.min(128 * s, ScrW() * 0.16))
        hudText(mode, "mrpHudRank", right, ScrH() - 27 * s, HUD_TEXT, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
    end
end

function PLUGIN:HUDPaint()
    local client = LocalPlayer()
    local character = client:GetCharacter()
    if (!character or !client:Alive() or IsValid(ix.gui.menu) or IsValid(ix.gui.mrpMenu)) then return end

    local s = hudScale()
    drawCompass(client, s)
    drawIdentity(client, character, s)
    drawStatus(client, s)
    drawAmmo(client, s)
end


-- ===== Toggle-приседание и единственный источник счётчика патронов =====
local crouchToggle = false

local function crouchToggleBlocked(client)
    if (!IsValid(client) or !client:Alive() or !client:GetCharacter() or client:InVehicle()) then return true end
    if (vgui.CursorVisible() or (gui and gui.IsGameUIVisible and gui.IsGameUIVisible())) then return true end
    if (IsValid(ix.gui.menu) or IsValid(ix.gui.mrpMenu)) then return true end
    if (IsValid(ix.gui.chat) and ix.gui.chat:IsVisible()) then return true end
    return false
end

local function hudPluginActive()
    if (!ix or !ix.plugin or !ix.plugin.list) then return false end
    for _, plugin in pairs(ix.plugin.list) do
        if (plugin == PLUGIN) then return true end
    end
    return false
end

-- Обновление вне HUDPaint нужно, чтобы смерть, меню, cl_drawhud 0 или отключение плагина
-- не оставляли старый прогресс метки до следующего кадра отрисовки.
hook.Add("Think", "mrpTacticalCrouchIconAnimation", function()
    local client = LocalPlayer()
    local hudEnabled = false

    if (hudPluginActive() and IsValid(client) and client:Alive() and client:GetCharacter()) then
        hudEnabled = true
    end

    local drawHudConVar = GetConVar("cl_drawhud")
    if (drawHudConVar and !drawHudConVar:GetBool()) then
        hudEnabled = false
    end

    if (hudEnabled and ix.gui and (IsValid(ix.gui.menu) or IsValid(ix.gui.mrpMenu))) then
        hudEnabled = false
    end

    updateCrouchIconAnimation(client, hudEnabled)
end)

-- Helix рисует собственную панель патронов через GM:HUDPaintBackground.
-- Глушим только её, когда наш drawAmmo() действительно получит те же данные.
-- Без false Helix сохраняет свой HUD как fallback (например, для Clip1() < 0).
function PLUGIN:CanDrawAmmoHUD(weapon)
    if (!hudPluginActive()) then return end

    local customWeapon = customAmmoData(LocalPlayer())
    if (customWeapon == weapon) then
        return false
    end
end

-- Ctrl обычно отправляет +duck. Перехватываем только эту команду, когда игровой ввод активен.
hook.Add("PlayerBindPress", "mrpTacticalCrouchToggle", function(client, bind, pressed)
    if (!hudPluginActive()) then crouchToggle = false return end
    if (client != LocalPlayer() or !string.find(string.lower(bind or ""), "+duck", 1, true)) then return end
    if (crouchToggleBlocked(client)) then
        crouchToggle = false
        return
    end

    if (pressed) then crouchToggle = !crouchToggle end
    return true
end)

-- Передаём IN_DUCK через пользовательскую команду, не меняя серверные данные/ядро Helix.
hook.Add("CreateMove", "mrpTacticalCrouchToggle", function(cmd)
    local client = LocalPlayer()
    if (!hudPluginActive() or crouchToggleBlocked(client)) then
        crouchToggle = false
        return
    end

    if (crouchToggle and client:OnGround()) then
        cmd:SetButtons(bit.bor(cmd:GetButtons(), IN_DUCK))
    end
end)

-- Это управляет только именованными элементами движка Garry's Mod CHudAmmo.
-- Собственный ammo HUD Helix рисуется отдельно и фильтруется выше через CanDrawAmmoHUD.
hook.Add("HUDShouldDraw", "mrpTacticalAmmoSingleCounter", function(name)
    if (name != "CHudAmmo" and name != "CHudSecondaryAmmo") then return end
    if (!hudPluginActive()) then return end

    -- Движковые CHudAmmo/CHudSecondaryAmmo подавляются только при доступности drawAmmo().
    -- Helix fallback для этого случая отдельно управляется методом CanDrawAmmoHUD выше.
    if (customAmmoData(LocalPlayer())) then return false end
end)

-- Безопасная диагностика внешнего SWEP HUD: не меняет оружие и не отключает его DrawHUD.
-- Нужна, когда смонтированный Workshop-аддон рисует собственный счётчик/режим огня.
concommand.Add("mrp_hud_weapon_drawhud_info", function()
    local client = LocalPlayer()
    local weapon = IsValid(client) and client:GetActiveWeapon()
    if (!IsValid(weapon)) then
        print("[MRP HUD] Активное оружие не найдено.")
        return
    end

    local class = weapon:GetClass()
    local stored = weapons.GetStored(class) or {}
    local baseClass = stored.Base
    local baseStored = isstring(baseClass) and weapons.GetStored(baseClass) or nil
    local ownDrawHUD = stored.DrawHUD
    local resolvedDrawHUD = weapon.DrawHUD

    local function sourceInfo(fn)
        if (!isfunction(fn) or !debug or !debug.getinfo) then return "не задан" end
        local ok, info = pcall(debug.getinfo, fn, "S")
        if (!ok or !info) then return "источник недоступен" end
        return string.format("%s:%s", tostring(info.short_src or info.source), tostring(info.linedefined or "?"))
    end

    local clip = weapon:Clip1()
    local ammoType = weapon:GetPrimaryAmmoType()
    print(string.format("[MRP HUD] Класс: %s | Base: %s | Clip1: %s | AmmoType: %s | DrawAmmo: %s",
        class, tostring(baseClass or "не задан"), tostring(clip), tostring(ammoType), tostring(weapon.DrawAmmo)))
    print(string.format("[MRP HUD] DrawHUD оружия: %s | DrawHUD унаследованный/разрешённый: %s",
        sourceInfo(ownDrawHUD), sourceInfo(resolvedDrawHUD)))
    if (baseStored and isfunction(baseStored.DrawHUD)) then
        print("[MRP HUD] DrawHUD базового SWEP: " .. sourceInfo(baseStored.DrawHUD))
    end
end)

-- ===== Осмотр предмета: компактная информационная плашка =====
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
    local s = hudScale()
    local w = math.min(380 * s, ScrW() * 0.32)
    local descriptionWidth = math.max(150, w - 18 * s)
    local cacheKey = description .. "\n" .. tostring(math.floor(descriptionWidth))
    markupCache[cacheKey] = markupCache[cacheKey]
        or markup.Parse("<font=mrpHudRank><color=225,228,220>" .. markup.Escape(description) .. "</color></font>", descriptionWidth)

    local text = markupCache[cacheKey]
    local x, y = math.floor(ScrW() * 0.027), math.floor(ScrH() * 0.69)
    local headerH = math.floor(25 * s)
    local bodyH = text:GetHeight() + 10 * s

    surface.SetDrawColor(HUD_BG)
    surface.DrawRect(x, y, w, headerH + bodyH)
    surface.SetDrawColor(HUD_EDGE)
    surface.DrawRect(x, y + headerH, w, 1)

    local itemTitle = fitHudText(tostring(item.name or "ПРЕДМЕТ"), "mrpHudLabel", w - 16 * s)
    hudText(itemTitle, "mrpHudLabel", x + 8 * s, y + 3 * s, HUD_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    text:Draw(x + 8 * s, y + headerH + 5 * s)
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
    local fraction = holdStart and math.Clamp((CurTime() - holdStart) / M.pickupTime, 0, 1) or 0
    local y = ScrH() - 42 * s
    local label = fraction > 0
        and string.format("ПОДБОР  %02d%%", math.floor(fraction * 100))
        or "УДЕРЖИВАЙТЕ E — ПОДОБРАТЬ"
    label = fitHudText(label, "mrpHudPrompt", math.max(120, ScrW() - 32 * s))

    draw.SimpleTextOutlined(label, "mrpHudPrompt", ScrW() / 2, y, HUD_TEXT,
        TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1, HUD_SHADOW)
end)
