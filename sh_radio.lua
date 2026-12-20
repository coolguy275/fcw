-- Голосовая рация: /rc настраивает частоту, клавиша B (удерживать) говорит в эфир.
-- Слышат все, у кого есть рация и такая же частота.

ix.command.Add("Rc", {
    description = "Настроить частоту рации (0 - 999.9)",
    OnRun = function(self, client)
        local character = client:GetCharacter()
        if (!character:GetInventory():HasItem("mrp_radio")) then return "У вас нет рации" end

        net.Start("mrpRadioMenu")
        net.Send(client)
    end
})

if (SERVER) then
    util.AddNetworkString("mrpRadioMenu")
    util.AddNetworkString("mrpRadioFreq")
    util.AddNetworkString("mrpRadioTalk")

    local function hasRadio(client)
        local character = client:GetCharacter()
        local inventory = character and character:GetInventory()
        return inventory != nil and inventory:HasItem("mrp_radio") != false
    end

    net.Receive("mrpRadioFreq", function(_, client)
        local freq = net.ReadFloat()
        if (!(freq >= 0 and freq <= 999.9) or !hasRadio(client)) then return end

        -- храним в десятых долях, чтобы сравнивать целые числа
        client:SetNetVar("mrpFreq", math.floor(freq * 10 + 0.5))
        client:Notify(string.format("Рация настроена на частоту %.1f", freq))
    end)

    net.Receive("mrpRadioTalk", function(_, client)
        local talk = net.ReadBool() and client:Alive() and hasRadio(client) and client:GetNetVar("mrpFreq") != nil
        client.mrpRadioTalk = talk or nil
        client:SetNetVar("mrpRadioOn", talk or nil)
    end)

    -- наличие рации проверяется раз в полсекунды, а не в каждом вызове голосового хука
    timer.Create("mrpRadioCheck", 0.5, 0, function()
        for _, client in ipairs(player.GetAll()) do
            client.mrpHasRadio = hasRadio(client)

            if (client.mrpRadioTalk and (!client:Alive() or !client.mrpHasRadio)) then
                client.mrpRadioTalk = nil
                client:SetNetVar("mrpRadioOn", nil)
            end
        end
    end)

    hook.Add("PlayerCanHearPlayersVoice", "mrpRadioVoice", function(listener, talker)
        if (!talker.mrpRadioTalk or listener == talker) then return end
        if (talker:GetData("mrpGag")) then return false end

        if (listener:Alive() and listener.mrpHasRadio
            and listener:GetNetVar("mrpFreq") == talker:GetNetVar("mrpFreq")) then
            return true, false
        end
    end)

    -- новая жизнь или смена персонажа: рацию нужно настроить заново
    hook.Add("PlayerLoadedCharacter", "mrpRadioReset", function(client)
        client.mrpRadioTalk = nil
        client:SetNetVar("mrpRadioOn", nil)
        client:SetNetVar("mrpFreq", nil)
    end)
else
    local talking = false

    local function setTalking(state)
        if (talking == state) then return end
        talking = state

        net.Start("mrpRadioTalk")
            net.WriteBool(state)
        net.SendToServer()

        permissions.EnableVoiceChat(state)
        surface.PlaySound(state and "npc/combine_soldier/vo/on2.wav" or "npc/combine_soldier/vo/off2.wav")
    end

    local function tune(text)
        local freq = tonumber((string.gsub(text or "", ",", ".")))

        if (!freq or !(freq >= 0 and freq <= 999.9)) then
            print("Введите частоту от 0 до 999.9, например: rc 100.5")
            ix.util.Notify("Введите число от 0 до 999.9")
            return
        end

        net.Start("mrpRadioFreq")
            net.WriteFloat(freq)
        net.SendToServer()
    end

    local function openWindow()
        local current = LocalPlayer():GetNetVar("mrpFreq")

        Derma_StringRequest("Рация", "Частота от 0 до 999.9", current and string.format("%.1f", current / 10) or "",
            tune, nil, "Настроить", "Отмена")
    end

    net.Receive("mrpRadioMenu", openWindow)

    -- консоль: "rc 100.5" настраивает сразу, "rc" без числа открывает окно
    concommand.Add("rc", function(_, _, args)
        if (!LocalPlayer():GetCharacter()) then return end

        if (args[1]) then
            -- консоль может разбить "100.5" или "100,5" на части, поэтому склеиваем
            tune(table.concat(args, ""))
        else
            gui.HideGameUI()
            openWindow()
        end
    end, nil, "Частота рации: rc 100.5")

    hook.Add("PlayerButtonDown", "mrpRadioKey", function(client, key)
        if (key != KEY_B or client != LocalPlayer() or !IsFirstTimePredicted()) then return end
        if (vgui.CursorVisible() or gui.IsGameUIVisible() or !client:GetCharacter() or !client:Alive()) then return end

        if (!client:GetNetVar("mrpFreq")) then
            ix.util.Notify("Сначала настройте рацию: /rc")
            return
        end

        setTalking(true)
    end)

    hook.Add("Think", "mrpRadioRelease", function()
        if (talking and (!input.IsKeyDown(KEY_B) or !LocalPlayer():Alive())) then setTalking(false) end
    end)

    hook.Add("HUDPaint", "mrpRadioHUD", function()
        local client = LocalPlayer()
        local freq = client:GetNetVar("mrpFreq")
        if (!freq or !client:GetCharacter()) then return end

        local on = client:GetNetVar("mrpRadioOn")
        draw.SimpleTextOutlined(string.format("%s %.1f", on and "В ЭФИРЕ" or "Рация", freq / 10), "DermaLarge",
            ScrW() - 24, ScrH() * 0.7, on and Color(90, 220, 90) or Color(200, 200, 200),
            TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER, 1, color_black)
    end)
end
