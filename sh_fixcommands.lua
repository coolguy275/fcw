-- /r без текста и свои точки возрождения (не зависят от плагина spawns в Helix)
local PLUGIN = PLUGIN

-- Префикс "/r " Helix распознаёт только с текстом после него. Без текста или если чат-класс
-- не зарегистрировался, сообщение уходило в команды и давало "Такой команды не существует".
if (SERVER) then
    for _, name in ipairs({"R", "Radio"}) do
        ix.command.Add(name, {
            description = "Рация своей стороны: /r текст",
            arguments = bit.bor(ix.type.text, ix.type.optional),
            OnCheckAccess = function() return true end,
            OnRun = function(self, client, text)
                if (!text or string.Trim(text) == "") then return "Напишите сообщение: /r текст" end

                if (!ix.chat.classes.radio) then PLUGIN:InitializedChatClasses() end
                ix.chat.Send(client, "radio", text)
            end
        })
    end
end

-- точки хранятся отдельно для каждой карты
local function load() return ix.data.Get("mrpSpawns", {}, false, false) end
local function save(points) ix.data.Set("mrpSpawns", points, false, false) end

for command, side in pairs({SpawnRF = "rf", SpawnCHRI = "chri"}) do
    ix.command.Add(command, {
        description = "Поставить точку спавна здесь: " .. ix.mrp.sides[side].name,
        adminOnly = true,
        OnRun = function(self, client)
            local points = load()
            points[side] = points[side] or {}
            table.insert(points[side], client:GetPos())
            save(points)

            return "Точка добавлена: " .. ix.mrp.sides[side].name .. " (всего " .. #points[side] .. ")"
        end
    })
end

ix.command.Add("SpawnClear", {
    description = "Убрать точки спавна в радиусе 120",
    adminOnly = true,
    OnRun = function(self, client)
        local points, count = load(), 0

        for _, list in pairs(points) do
            for i = #list, 1, -1 do
                if (list[i]:Distance(client:GetPos()) <= 120) then
                    table.remove(list, i)
                    count = count + 1
                end
            end
        end

        save(points)
        return "Убрано точек: " .. count
    end
})

if (SERVER) then
    hook.Add("PostPlayerLoadout", "mrpSpawns", function(client)
        if (!client:GetCharacter()) then return end

        local list = load()[ix.mrp.Side(client)]
        if (list and #list > 0) then client:SetPos(list[math.random(#list)]) end
    end)
end
