-- Снятие шлема и прочих деталей с моделей формы: автоматически и вручную (/ModelEdit)
-- всё, кроме формы: шлемы, головные уборы, воротник, жилеты, сумки, маски
local HELMET = {"helm", "shlem", "kaska", "каск", "ssh", "6b47", "collar", "vorot", "воротн", "hat", "shapk", "шапк",
    "ushank", "panam", "beret", "beanie", "hood", "bandan", "kepka", "furazh", "headgear", "head_gear",
    "vest", "armor", "bron", "bag", "pack", "pouch", "mask", "balaclava", "glasses", "scarf"}
local INVISIBLE = "models/effects/vol_light001"

local function ours(model) return string.lower(model):find("own_history", 1, true) != nil end

local function isHelmet(name)
    name = string.lower(name or "")

    for _, word in ipairs(HELMET) do
        if (name:find(word, 1, true)) then return true end
    end

    return false
end

if (CLIENT) then
    local function send(kind, index, value)
        net.Start("mrpModelFixSet")
            net.WriteString(kind)
            net.WriteUInt(index, 8)
            net.WriteUInt(value, 8)
        net.SendToServer()
    end

    local frame

    net.Receive("mrpModelFixOpen", function()
        local client = LocalPlayer()
        if (IsValid(frame)) then frame:Remove() end

        frame = vgui.Create("DFrame")
        frame:SetSize(760, 560)
        frame:Center()
        frame:SetTitle("Детали модели: " .. client:GetModel())
        frame:MakePopup()

        local view = frame:Add("DModelPanel")
        view:Dock(LEFT)
        view:SetWide(360)
        view:SetModel(client:GetModel())
        view:SetFOV(28)
        view:SetLookAt(Vector(0, 0, 52))
        view:SetCamPos(Vector(100, 0, 56))
        view.LayoutEntity = function(_, entity)
            entity:SetSkin(client:GetSkin())

            for _, group in ipairs(client:GetBodyGroups()) do
                entity:SetBodygroup(group.id, client:GetBodygroup(group.id))
            end

            for i = 0, #client:GetMaterials() - 1 do entity:SetSubMaterial(i, client:GetSubMaterial(i)) end
        end

        local list = frame:Add("DScrollPanel")
        list:Dock(FILL)

        for _, group in ipairs(client:GetBodyGroups()) do
            if (group.num > 1) then
                local button = list:Add("DButton")
                button:Dock(TOP)
                button:SetText("Деталь «" .. group.name .. "»: следующий вариант")
                button.DoClick = function()
                    send("group", group.id, (client:GetBodygroup(group.id) + 1) % group.num)
                end
            end
        end

        for index, material in ipairs(client:GetMaterials()) do
            local button = list:Add("DButton")
            button:Dock(TOP)
            button:SetText("Скрыть/показать: " .. string.GetFileFromFilename(material))
            button.DoClick = function()
                send("material", index - 1, client:GetSubMaterial(index - 1) == "" and 1 or 0)
            end
        end
    end)

    return
end

util.AddNetworkString("mrpModelFixOpen")
util.AddNetworkString("mrpModelFixSet")

local function load() return ix.data.Get("mrpModelFix", {}, true, true) end

local function apply(client)
    if (!IsValid(client) or !client:GetCharacter() or !ours(client:GetModel())) then
        if (IsValid(client)) then client:SetSubMaterial() end
        return
    end

    client:SetSubMaterial()

    -- автоматически: детали и текстуры, в названии которых есть шлем
    for _, group in ipairs(client:GetBodyGroups()) do
        local current = group.submodels[client:GetBodygroup(group.id)]

        if (group.num > 1 and !table.HasValue(ix.mrp.gearGroups, string.lower(group.name))
            and (isHelmet(current) or isHelmet(group.name))) then
            local best

            for i = 0, group.num - 1 do
                local name = group.submodels[i] or ""

                if (name == "" or name:find("blank", 1, true)) then best = i break end
                if (!best and !isHelmet(name)) then best = i end
            end

            if (best) then client:SetBodygroup(group.id, best) end
        end
    end

    for index, material in ipairs(client:GetMaterials()) do
        if (isHelmet(material)) then client:SetSubMaterial(index - 1, INVISIBLE) end
    end

    -- то, что админ настроил вручную
    local fix = load()[string.lower(client:GetModel())]
    if (!fix) then return end

    for id, value in pairs(fix.group or {}) do client:SetBodygroup(tonumber(id), value) end

    for index, hide in pairs(fix.material or {}) do
        client:SetSubMaterial(tonumber(index), hide == 1 and INVISIBLE or nil)
    end
end

local function later(client)
    timer.Simple(0.5, function() apply(client) end)
end

hook.Add("PlayerModelChanged", "mrpModelFix", later)
hook.Add("PostPlayerLoadout", "mrpModelFix", later)

net.Receive("mrpModelFixSet", function(_, client)
    local kind, index, value = net.ReadString(), net.ReadUInt(8), net.ReadUInt(8)
    if (!client:IsAdmin() or (kind != "group" and kind != "material")) then return end

    local path = string.lower(client:GetModel())
    local data = load()
    data[path] = data[path] or {}
    data[path][kind] = data[path][kind] or {}
    data[path][kind][tostring(index)] = value
    ix.data.Set("mrpModelFix", data, true, true)

    for _, ply in ipairs(player.GetAll()) do
        if (string.lower(ply:GetModel()) == path) then apply(ply) end
    end
end)

ix.command.Add("ModelEdit", {
    description = "Убрать детали с модели формы (на своём персонаже)",
    adminOnly = true,
    OnRun = function(self, client)
        net.Start("mrpModelFixOpen")
        net.Send(client)
    end
})
