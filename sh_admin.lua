-- Админ-команды и выдача админки. Права хранятся в data/ и переживают перезапуск.
-- Первый раз выдайте себе из консоли сервера: mrp_admin STEAM_0:X:XXXXXX superadmin

local function load() return ix.data.Get("mrpAdmins", {}, true, true) end

local function setRank(steamid, rank)
    local list = load()
    list[steamid] = rank
    ix.data.Set("mrpAdmins", list, true, true)

    for _, ply in ipairs(player.GetAll()) do
        if (ply:SteamID() == steamid) then
            ply:SetUserGroup(rank or "user")
            ply:Notify(rank and ("Вам выданы права: " .. rank) or "Админка снята")
        end
    end
end

if (SERVER) then
    hook.Add("PlayerInitialSpawn", "mrpAdmins", function(client)
        timer.Simple(1, function()
            if (!IsValid(client)) then return end

            local rank = load()[client:SteamID()]
            if (rank) then client:SetUserGroup(rank) end
        end)
    end)

    -- только из консоли сервера
    concommand.Add("mrp_admin", function(client, _, _, line)
        if (IsValid(client)) then return end

        local steamid, rank = line:match("(STEAM_%d:%d:%d+)%s*(%a*)")
        if (!steamid) then print("mrp_admin STEAM_0:X:XXXXXX [admin|superadmin|user]") return end

        rank = (rank == "" and "superadmin") or rank
        if (rank != "admin" and rank != "superadmin" and rank != "user") then print("Неизвестный ранг") return end

        setRank(steamid, rank != "user" and rank or nil)
        print(steamid .. " -> " .. rank)
    end)
end

local function add(name, description, arguments, run, super)
    ix.command.Add(name, {
        description = description,
        adminOnly = !super,
        superAdminOnly = super,
        arguments = arguments,
        OnRun = run
    })
end

-- команда над игроком: обычный админ не может действовать на суперадмина
local function onPlayer(name, description, run)
    add(name, description, {ix.type.player}, function(self, client, target)
        if (target:IsSuperAdmin() and !client:IsSuperAdmin()) then return "Нельзя: это суперадмин" end

        return run(client, target) or (name .. ": " .. target:Name())
    end)
end

onPlayer("AGoto", "Телепорт к игроку", function(client, target)
    client.mrpReturn = client:GetPos()
    client:SetPos(target:GetPos() + target:GetForward() * 50)
end)

onPlayer("ABring", "Телепортировать игрока к себе", function(client, target)
    target.mrpReturn = target:GetPos()
    target:SetPos(client:GetPos() + client:GetForward() * 50)
end)

onPlayer("AReturn", "Вернуть игрока на прежнее место", function(client, target)
    if (!target.mrpReturn) then return "Возвращать некуда" end

    target:SetPos(target.mrpReturn)
    target.mrpReturn = nil
end)

onPlayer("AHeal", "Полностью вылечить", function(client, target)
    target:SetHealth(target:GetMaxHealth())
    local character = target:GetCharacter()
    if (character) then character:SetData("limbs", {}) end
end)

onPlayer("ASlay", "Убить", function(client, target) target:Kill() end)
onPlayer("ARespawn", "Воскресить", function(client, target) target:Spawn() end)

onPlayer("AFreeze", "Заморозить или разморозить", function(client, target)
    target.mrpFrozen = !target.mrpFrozen
    target:Freeze(target.mrpFrozen)
end)

onPlayer("AGod", "Бессмертие вкл/выкл", function(client, target)
    if (target:HasGodMode()) then target:GodDisable() else target:GodEnable() end
end)

add("AKick", "Кикнуть: игрок, причина", {ix.type.player, bit.bor(ix.type.text, ix.type.optional)},
    function(self, client, target, reason)
        if (target:IsSuperAdmin() and !client:IsSuperAdmin()) then return "Нельзя: это суперадмин" end
        target:Kick(reason or "Кик администратором")
    end)

add("ABan", "Бан: игрок, минуты (0 = навсегда), причина", {ix.type.player, ix.type.number, bit.bor(ix.type.text, ix.type.optional)},
    function(self, client, target, minutes, reason)
        if (target:IsSuperAdmin() and !client:IsSuperAdmin()) then return "Нельзя: это суперадмин" end

        local name = target:Name()
        target:Ban(math.max(0, math.floor(minutes)), false)
        target:Kick(reason or "Бан")
        game.ConsoleCommand("writeid\n")

        return "Забанен: " .. name
    end)

add("AUnban", "Разбан по SteamID", {ix.type.text}, function(self, client, steamid)
    -- строгая проверка: текст уходит в консоль сервера
    if (!steamid:match("^STEAM_%d:%d:%d+$")) then return "Формат: STEAM_0:X:XXXXXX" end

    game.ConsoleCommand("removeid " .. steamid .. "\nwriteid\n")
    return "Разбанен: " .. steamid
end)

add("AGive", "Выдать предмет: игрок, ID предмета (например mrp_radio)", {ix.type.player, ix.type.string},
    function(self, client, target, id)
        local character = target:GetCharacter()
        if (!character or !ix.item.list[id]) then return "Нет такого предмета или персонажа" end
        if (character:GetInventory():Add(id) == false) then return "Нет места в инвентаре" end

        return "Выдано " .. id .. ": " .. target:Name()
    end)

add("AClearBodies", "Убрать все тела", {}, function()
    local count = 0

    for _, entity in ipairs(ents.FindByClass("prop_ragdoll")) do
        if (entity:GetNetVar("mrpBody")) then
            entity:Remove()
            count = count + 1
        end
    end

    return "Убрано тел: " .. count
end)

add("AdminGrant", "Выдать админку", {ix.type.player}, function(self, client, target)
    if (target:IsSuperAdmin()) then return "Это суперадмин" end

    setRank(target:SteamID(), "admin")
    return "Админка выдана: " .. target:Name()
end, true)

add("AdminRevoke", "Снять админку", {ix.type.player}, function(self, client, target)
    if (target:IsSuperAdmin()) then return "Права суперадмина снимаются только из консоли сервера" end

    setRank(target:SteamID(), nil)
    return "Админка снята: " .. target:Name()
end, true)
