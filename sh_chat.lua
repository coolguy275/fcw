local PLUGIN = PLUGIN

local CHAT_RANKS = {
    ["Private"] = "Рядовой", ["Private First Class"] = "Ефрейтор",
    ["Corporal"] = "Ефрейтор", ["Junior Sergeant"] = "Младший сержант",
    ["Sergeant"] = "Сержант", ["Senior Sergeant"] = "Старший сержант",
    ["First Sergeant"] = "Старшина", ["Warrant Officer"] = "Прапорщик",
    ["Lieutenant"] = "Лейтенант", ["Senior Lieutenant"] = "Старший лейтенант",
    ["Captain"] = "Капитан", ["Major"] = "Майор",
    ["Lieutenant Colonel"] = "Подполковник", ["Colonel"] = "Полковник"
}

local function icName(client)
    local c = client:GetCharacter()
    local callsign = c:GetCallsign()
    local rank = tostring(c:GetRank() or "")
    rank = CHAT_RANKS[rank] or rank
    local text = string.format("%s | %s", ix.mrp.Short(c), rank)

    if (callsign and callsign != "") then text = text .. string.format(' | "%s"', callsign) end

    return text
end

local CHANNEL = Color(158, 162, 155)
local SPEAKER = Color(222, 216, 173)

local function speech(verb, channel)
    return function(self, speaker, text)
        if (!IsValid(speaker) or !speaker:GetCharacter()) then return end
        local name = icName(speaker)

        if (!ix.mrp.Knows(LocalPlayer(), speaker)) then
            local description = speaker:GetCharacter():GetDescription()
            if (description:utf8len() > 40) then description = description:utf8sub(1, 37) .. "..." end
            name = "[" .. description .. "]"
        end

        chat.AddText(CHANNEL, "[" .. channel .. "] ", SPEAKER, name, CHANNEL, " · ", color_white, text)
    end
end

local function hasRadio(client)
    local c = client:GetCharacter()
    return c and c:GetInventory() and c:GetInventory():HasItem("mrp_radio")
end

function PLUGIN:InitializedChatClasses()
    for class, data in pairs({
        ic = {verb = "говорит", channel = "ЛОК"},
        w = {verb = "шепчет", channel = "ШЁПОТ"},
        y = {verb = "кричит", channel = "КРИК"}
    }) do
        ix.chat.classes[class].OnChatAdd = speech(data.verb, data.channel)
    end

    ix.chat.classes.ooc.OnChatAdd = function(self, speaker, text)
        if (!IsValid(speaker) or !speaker:GetCharacter()) then return end

        chat.AddText(CHANNEL, "[ООС] ", SPEAKER,
            ix.mrp.FullName(speaker), CHANNEL, " · ", color_white, text)
    end

    ix.chat.Register("radio", {
        prefix = {"/R", "/Radio"},
        description = "Рация своей стороны",
        CanSay = function(self, speaker, text)
            if (speaker:Alive() and hasRadio(speaker)) then return true end
            speaker:Notify("У вас нет рации")
            return false
        end,
        CanHear = function(self, speaker, listener)
            return listener:Alive() and ix.mrp.Side(listener) == ix.mrp.Side(speaker) and hasRadio(listener)
        end,
        OnChatAdd = function(self, speaker, text)
            if (!IsValid(speaker) or !speaker:GetCharacter()) then return end
            chat.AddText(CHANNEL, "[РАДИО] ", SPEAKER, icName(speaker), CHANNEL, " · ", color_white, text)
        end
    })

    -- /me, /it, /do: незнакомец подписан описанием, а не именем
    local PURPLE = Color(200, 150, 235)

    local function who(speaker)
        if (ix.mrp.Knows(LocalPlayer(), speaker)) then return icName(speaker) end
        return "[" .. speaker:GetCharacter():GetDescription():utf8sub(1, 37) .. "]"
    end

    if (ix.chat.classes.me) then
        ix.chat.classes.me.OnChatAdd = function(self, speaker, text)
            if (!IsValid(speaker) or !speaker:GetCharacter()) then return end
            chat.AddText(PURPLE, "* " .. who(speaker) .. " " .. text)
        end
    end

    ix.chat.Register("mrpdo", {
        prefix = {"/Do"},
        description = "Описание происходящего вокруг",
        CanHear = ix.config.Get("chatRange", 280),
        OnChatAdd = function(self, speaker, text)
            if (!IsValid(speaker) or !speaker:GetCharacter()) then return end
            chat.AddText(PURPLE, "** " .. text .. " (" .. who(speaker) .. ")")
        end
    })

    ix.chat.Register("command", {
        prefix = {"/Cmd"},
        description = "Канал командования своей стороны",
        CanSay = function(self, speaker)
            if ((speaker:IsAdmin() or ix.mrp.IsCmd(speaker)) and speaker:Alive() and hasRadio(speaker)) then return true end
            speaker:Notify("Нужны роль cmd и рация")
            return false
        end,
        CanHear = function(self, speaker, listener)
            return listener:Alive() and (listener:IsAdmin() or ix.mrp.IsCmd(listener))
                and ix.mrp.Side(listener) == ix.mrp.Side(speaker) and hasRadio(listener)
        end,
        OnChatAdd = function(self, speaker, text)
            if (!IsValid(speaker) or !speaker:GetCharacter()) then return end
            chat.AddText(CHANNEL, "[КОМАНДОВАНИЕ] ", SPEAKER, icName(speaker), CHANNEL, " · ", color_white, text)
        end
    })

    ix.chat.Register("mrpmute", {
        CanSay = function() return true end,
        CanHear = function() return true end,
        OnChatAdd = function(self, speaker, text, anonymous, data)
            chat.AddText(Color(40, 140, 230), data.admin, color_white, data.minutes > 0 and " замьютил " or " снял мьют с ",
                Color(225, 45, 45), data.target, color_white, data.minutes > 0 and " на " or "",
                Color(40, 200, 70), data.minutes > 0 and data.duration or "",
                color_white, data.minutes > 0 and ". (" .. data.reason .. ")" or "")
        end
    })
end

ix.command.Add("Mute", {
    description = "Мьют ООС: игрок, минуты (0 = снять), причина",
    OnCheckAccess = function(self, client) return client:IsAdmin() or ix.mrp.IsCmd(client) end,
    arguments = {ix.type.player, ix.type.number, bit.bor(ix.type.text, ix.type.optional)},
    OnRun = function(self, client, target, minutes, reason)
        if (target:IsAdmin() and !client:IsAdmin()) then return "Нельзя замьютить админа" end
        minutes = math.floor(math.Clamp(minutes, 0, 10080))
        target:SetData("mrpMute", minutes > 0 and os.time() + minutes * 60 or nil)

        local duration = minutes % 60 == 0 and (minutes / 60) .. " ч"
            or minutes .. " мин"

        ix.chat.Send(client, "mrpmute", "-", false, nil, {
            admin = client:GetCharacter() and ix.mrp.FullName(client) or client:Name(),
            target = target:GetCharacter() and ix.mrp.FullName(target) or target:Name(),
            minutes = minutes, duration = duration, reason = reason or "Правила чата"
        })
    end
})

if (SERVER) then
    function PLUGIN:PrePlayerMessageSend(client, chatType)
        if ((chatType == "ooc" or chatType == "looc") and client:GetData("mrpMute", 0) > os.time()) then
            client:Notify("Вы замьючены ещё " .. math.ceil((client:GetData("mrpMute") - os.time()) / 60) .. " мин.")
            return false
        end
    end
end

ix.command.Add("Gag", {
    description = "Выключить или вернуть игроку голос",
    OnCheckAccess = function(self, client) return client:IsAdmin() or ix.mrp.IsCmd(client) end,
    arguments = {ix.type.player},
    OnRun = function(self, client, target)
        if (target:IsAdmin() and !client:IsAdmin()) then return "Нельзя замьютить админа" end

        local gag = !target:GetData("mrpGag") or nil
        target:SetData("mrpGag", gag)
        return target:Name() .. (gag and ": голос выключен" or ": голос включён")
    end
})

if (SERVER) then
    hook.Add("PlayerCanHearPlayersVoice", "mrpGag", function(_, talker)
        if (talker:GetData("mrpGag")) then return false end
    end)
end

-- пункты меню C: вызов администратора и объявление
ix.command.Add("CallAdmin", {
    description = "Позвать администратора",
    arguments = {ix.type.text},
    OnRun = function(self, client, text)
        if ((client.mrpNextCall or 0) > CurTime()) then return "Подождите перед следующим вызовом" end
        client.mrpNextCall = CurTime() + 60

        for _, target in ipairs(player.GetAll()) do
            if (target:IsAdmin()) then
                target:ChatPrint("[Вызов] " .. client:Name() .. ": " .. text)
                target:EmitSound("buttons/blip1.wav")
            end
        end

        return "Вызов отправлен администраторам"
    end
})

ix.command.Add("Advert", {
    description = "Объявление всему серверу",
    arguments = {ix.type.text},
    OnRun = function(self, client, text)
        if (client:GetData("mrpMute", 0) > os.time()) then return "Вы замьючены" end
        if ((client.mrpNextAdvert or 0) > CurTime()) then return "Объявление можно давать раз в минуту" end
        client.mrpNextAdvert = CurTime() + 60

        for _, target in ipairs(player.GetAll()) do
            target:ChatPrint("[Объявление] " .. client:Name() .. ": " .. text)
        end
    end
})
