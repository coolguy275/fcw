local PLUGIN = PLUGIN

PLUGIN.name = "Military RP 1994-1996"
PLUGIN.author = "Military RP"
PLUGIN.description = "Экипировка, броня, тела, чат и HUD."

ix.config.SetDefault("inventoryWidth", 10)
ix.config.SetDefault("inventoryHeight", 10)

-- При создании персонажа вводятся только имя и описание.
-- Позывной назначает администратор (/CharSetCallsign), возраст в игре не используется;
-- поля оставлены (скрытыми), чтобы GetCallsign()/GetAge() не ломали другие файлы и меню.
ix.char.RegisterVar("callsign", {field = "callsign", fieldType = ix.type.string, default = "", bNoDisplay = true})
ix.char.RegisterVar("age", {field = "age", fieldType = ix.type.number, default = 19, bNoDisplay = true})

-- Описание: стандартный Helix требует 16+ символов И хотя бы один пробел (однословное описание
-- давало ошибку "invalid description"), а перенос строки молча вырезал, склеивая слова.
ix.config.SetDefault("minDescriptionLength", 5)

local descriptionVar = ix.char.vars.description

if (descriptionVar) then
    descriptionVar.OnValidate = function(self, value, payload)
        value = tostring(value or ""):gsub("[\r\n]+", " ")
        value = string.Trim((value:gsub("%s+", " ")))

        local minLength = ix.config.Get("minDescriptionLength", 5)

        if (value:utf8len() < minLength) then
            return false, "descMinLen", minLength
        end

        return value:utf8sub(1, 400)
    end
end
-- звание и должность назначает администратор
-- `rank` — зарезервированное слово в MySQL 8: Helix добавляет колонку без кавычек, ALTER падает,
-- и персонажи перестают создаваться/загружаться. Поэтому колонка называется mrp_rank,
-- а GetRank()/SetRank() остаются через alias.
ix.char.RegisterVar("mrpRank", {field = "mrp_rank", fieldType = ix.type.string, default = "Рядовой", bNoDisplay = true, alias = "rank"})
ix.char.RegisterVar("unit", {field = "unit", fieldType = ix.type.string, default = "", bNoDisplay = true})
ix.char.RegisterVar("position", {field = "position", fieldType = ix.type.string, default = "Стрелок", bNoDisplay = true})

-- Звание и подразделение меняют админы и игроки с ролью cmd (командование).
-- Роль cmd выдаёт и снимает только админ: /CmdGrant, /CmdRevoke.
local function canCommand(self, client)
    return client:IsAdmin() or ix.mrp.IsCmd(client)
end

for command, info in pairs({
    CharSetRank = {"Rank", "Звание"},
    CharSetUnit = {"Unit", "Подразделение"}
}) do
    ix.command.Add(command, {
        description = info[2] .. " персонажа (админ или роль cmd)",
        OnCheckAccess = canCommand,
        arguments = {ix.type.character, ix.type.text},
        OnRun = function(self, client, target, text)
            target["Set" .. info[1]](target, text)

            local targetPlayer = target:GetPlayer()
            if (IsValid(targetPlayer) and targetPlayer != client) then
                targetPlayer:Notify(info[2] .. " изменено: " .. text)
            end

            return target:GetName() .. ": " .. text
        end
    })
end

-- звание в игре меняют только админы
for command, var in pairs({CharSetPosition = "Position", CharSetCallsign = "Callsign"}) do
    ix.command.Add(command, {
        adminOnly = true,
        arguments = {ix.type.character, ix.type.text},
        OnRun = function(self, client, target, text)
            target["Set" .. var](target, text)
            return target:GetName() .. ": " .. text
        end
    })
end

ix.command.Add("CmdGrant", {
    description = "Выдать игроку роль cmd (право менять звание и подразделение)",
    adminOnly = true,
    arguments = {ix.type.player},
    OnRun = function(self, client, target)
        target:SetData("mrpCmd", true)
        target:Notify("Вам выдана роль cmd: вы можете менять звание и подразделение.")
        for _, ply in ipairs(player.GetAll()) do
            ply:ChatPrint(client:Name() .. " выдал игроку " .. target:Name() .. " роль CMD")
        end
    end
})

ix.command.Add("CmdRevoke", {
    description = "Снять с игрока роль cmd",
    adminOnly = true,
    arguments = {ix.type.player},
    OnRun = function(self, client, target)
        target:SetData("mrpCmd", nil)
        target:Notify("Роль cmd снята.")
        for _, ply in ipairs(player.GetAll()) do
            ply:ChatPrint(client:Name() .. " снял с игрока " .. target:Name() .. " роль CMD")
        end
    end
})

ix.command.Add("CharSkill", {
    description = "Выдать или снять навык: sniper, explosives, machinegun, medic, engineer",
    adminOnly = true,
    arguments = {ix.type.character, ix.type.string},
    OnRun = function(self, client, target, skill)
        skill = string.lower(skill)
        if (!ix.mrp.skills[skill]) then return "Нет такого навыка" end

        local skills = table.Copy(target:GetData("skills", {}))
        skills[skill] = !skills[skill] or nil
        target:SetData("skills", skills)

        return target:GetName() .. ": " .. ix.mrp.skills[skill] .. (skills[skill] and " выдано" or " снято")
    end
})

ix.config.SetDefault("scoreboardRecognition", true)

-- свои знакомы по умолчанию; чужую сторону нужно узнать (представиться на F3)
function PLUGIN:IsCharacterRecognized(character, id)
    local other = ix.char.loaded[id]
    local mine, theirs = ix.mrp.Faction(character).mrpSide, other and ix.mrp.Faction(other).mrpSide

    if (mine and mine == theirs) then return true end
end

-- Helix по умолчанию держит оружие опущенным: стрелять нельзя, viewmodel уходит за край экрана.
-- Хука ShouldWeaponBeRaised в Helix нет, поэтому используется его настройка weaponAlwaysRaised.
ix.config.SetDefault("weaponAlwaysRaised", true)

if (SERVER) then
    hook.Add("InitializedPlugins", "mrpAlwaysRaised", function()
        if (!ix.config.Get("weaponAlwaysRaised")) then ix.config.Set("weaponAlwaysRaised", true) end
    end)
end

-- В выборе остаются только Россия и Ичкерия: у всех остальных фракций (citizen и т.д.)
-- снимается isDefault, поэтому в меню создания персонажа их нет.
local function hideOtherFactions()
    for _, faction in pairs(ix.faction.indices) do
        if (!faction.mrpSide) then faction.isDefault = false end
    end
end

hook.Add("InitializedPlugins", "mrpHideOtherFactions", hideOtherFactions)
hook.Add("InitializedSchema", "mrpHideOtherFactions", hideOtherFactions)

-- руки и ключи всегда опущены: персонаж стоит с прямыми руками
hook.Add("InitPostEntity", "mrpLoweredHands", function()
    for _, class in ipairs({"ix_hands", "ix_keys"}) do
        local weapon = weapons.GetStored(class)
        if (weapon) then weapon.IsAlwaysLowered = true end
    end
end)

ix.util.Include("sh_admin.lua")
ix.util.Include("sh_skins.lua")
ix.util.Include("sh_health.lua")
ix.util.Include("sv_shock.lua")
ix.util.Include("sv_stamina.lua")
ix.util.Include("cl_shock.lua")
ix.util.Include("sh_chat.lua")
ix.util.Include("sh_customchat.lua")
ix.util.Include("sh_fixcommands.lua")
ix.util.Include("sh_modelfix.lua")
ix.util.Include("sh_radio.lua")
ix.util.Include("sv_plugin.lua")
ix.util.Include("sv_weapons.lua")
ix.util.Include("sh_autoweapons.lua")
ix.util.Include("sh_sizes.lua")
ix.util.Include("cl_plugin.lua")
ix.util.Include("cl_inventory.lua")
ix.util.Include("cl_weaponselect.lua")
ix.util.Include("sv_armor.lua")
ix.util.Include("cl_panel.lua")
ix.util.Include("sv_wardrobe.lua")
ix.util.Include("cl_wardrobe.lua")
