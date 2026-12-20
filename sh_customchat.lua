-- Совместимость с модом Custom Chat (Workshop 2799307109). Без мода остаётся обычный чат Helix.
local WORKSHOP_ID = "2799307109"

if (SERVER) then
    resource.AddWorkshop(WORKSHOP_ID) -- игроки скачают мод при входе

    hook.Add("InitPostEntity", "mrpCustomChat", function()
        -- личные сообщения мода идут через PlayerSay, и Helix произнёс бы их вслух: выключаем
        if (CustomChat) then RunConsoleCommand("custom_chat_enable_dms", "0") end
    end)

    return
end

local function takeOver()
    if (!CustomChat or !CustomChat.Enable or !CustomChat.IsEnabled()) then return end

    -- отключаем встроенный чат Helix, чтобы не было двух окон
    local other = ix.plugin.list and ix.plugin.list.chatbox

    if (other) then
        for _, name in ipairs({"CreateChat", "InitPostEntity", "PlayerBindPress", "OnPauseMenuShow",
            "HUDShouldDraw", "ScreenResolutionChanged", "ChatText"}) do
            other[name] = nil
            if (HOOKS_CACHE and HOOKS_CACHE[name]) then HOOKS_CACHE[name][other] = nil end
        end
    end

    if (IsValid(ix.gui.chat)) then ix.gui.chat:Remove() end

    CustomChat:Enable() -- возвращает chat.AddText, Open и Close моду
end

hook.Add("InitializedPlugins", "mrpCustomChat", takeOver)
hook.Add("InitPostEntity", "mrpCustomChat", function() timer.Simple(1, takeOver) end)
hook.Add("OnReloaded", "mrpCustomChat", function() timer.Simple(1, takeOver) end)
