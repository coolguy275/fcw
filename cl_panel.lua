-- Меню на клавише C: выпадающий список с подменю. Держите C, отпустите - закроется.
-- Shift + C у админа открывает обычное контекстное меню.
if (SERVER) then return end

local M = ix.mrp
M.donateURL = M.donateURL or "" -- впишите ссылку на донат

local BG, HOVER, TEXT = Color(48, 20, 20, 235), Color(110, 45, 42, 240), Color(232, 228, 226)

local RANKS = {"Рядовой", "Ефрейтор", "Младший сержант", "Сержант", "Старший сержант", "Старшина",
    "Прапорщик", "Лейтенант", "Старший лейтенант", "Капитан", "Майор", "Подполковник", "Полковник"}

local function isAdmin() return LocalPlayer():IsAdmin() end
local function isCmd() return isAdmin() or LocalPlayer():GetNetVar("mrpCmd", false) or M.IsCmd(LocalPlayer()) end

local function ask(title, callback)
    CloseDermaMenus()
    Derma_StringRequest(title, "Введите текст:", "", function(text)
        if (string.Trim(text) != "") then callback(text) end
    end, nil, "Отправить", "Отмена")
end

local function command(...)
    local args = {...}
    return function()
        CloseDermaMenus()
        ix.command.Send(unpack(args))
    end
end

local function recognize(level)
    return function()
        CloseDermaMenus()
        net.Start("ixRecognize")
            net.WriteUInt(level, 2)
        net.SendToServer()
    end
end

local function showID()
    CloseDermaMenus()
    local inventory = LocalPlayer():GetCharacter():GetInventory()

    for item in inventory:Iter() do
        if (item.uniqueID == "mrp_id") then
            net.Start("ixInventoryAction")
                net.WriteString("Show")
                net.WriteUInt(item.id, 32)
                net.WriteUInt(item.invID, 32)
                net.WriteTable({})
            net.SendToServer()
            return
        end
    end

    ix.util.Notify("У вас нет военного билета")
end


surface.CreateFont("mrpCItem", {font = "Roboto", size = 16, weight = 500, extended = true})

-- бинды хранятся на компьютере игрока
local function load(name) return util.JSONToTable(file.Read(name, "DATA") or "") or {} end
local binds = load("mrp_binds.txt")

local function save(name, data) file.Write(name, util.TableToJSON(data)) end

local function openBinds()
    local frame = vgui.Create("DFrame")
    frame:SetSize(520, 250)
    frame:Center()
    frame:SetTitle("Бинды: клавиша и текст (например /me козырнул)")
    frame:MakePopup()

    for i = 1, 6 do
        binds[i] = binds[i] or {key = 0, text = ""}
        local row = frame:Add("DPanel")
        row:Dock(TOP)
        row:DockMargin(0, 0, 0, 4)
        row:SetTall(28)
        row:SetPaintBackground(false)

        local key = row:Add("DBinder")
        key:Dock(LEFT)
        key:SetWide(110)
        key:SetValue(binds[i].key)
        key.OnChange = function(_, value) binds[i].key = value save("mrp_binds.txt", binds) end

        local entry = row:Add("DTextEntry")
        entry:Dock(FILL)
        entry:DockMargin(4, 0, 0, 0)
        entry:SetText(binds[i].text)
        entry:SetUpdateOnType(true)
        entry.OnValueChange = function(_, value) binds[i].text = value save("mrp_binds.txt", binds) end
    end
end

hook.Add("PlayerButtonDown", "mrpBinds", function(client, key)
    if (client != LocalPlayer() or !IsFirstTimePredicted()) then return end
    if (vgui.CursorVisible() or gui.IsGameUIVisible()) then return end

    for _, bind in pairs(binds) do
        if (bind.key == key and bind.text != "") then
            RunConsoleCommand("say", bind.text)
            return
        end
    end
end)

local function info(title, text)
    return function() Derma_Message(text, title, "Закрыть") end
end

local function paintMenu(menu)
    menu.Paint = function(_, w, h) draw.RoundedBox(4, 0, 0, w, h, BG) end
end

local function style(option, icon)
    if (icon) then option:SetIcon("icon16/" .. icon .. ".png") end
    option:SetFont("mrpCItem")
    option:SetTextColor(TEXT)
    option.Paint = function(this, w, h)
        if (this:IsHovered()) then
            surface.SetDrawColor(HOVER)
            surface.DrawRect(0, 0, w, h)
        end
    end
end

local function add(menu, text, icon, click)
    local option = menu:AddOption(text, function()
        surface.PlaySound("ui/buttonclick.wav")
        click()
    end)
    style(option, icon)
end

local function sub(menu, text, icon)
    local child, option = menu:AddSubMenu(text)
    style(option, icon)
    paintMenu(child)
    return child
end

local function gap(menu)
    local panel = vgui.Create("Panel")
    panel:SetTall(10)
    menu:AddPanel(panel)
end

local function playerMenu(menu, ply)
    local name = ply:Name()
    local list = sub(menu, name, "user")
    local ranks = sub(list, "Звание", "medal_gold_1")

    for _, rank in ipairs(RANKS) do add(ranks, rank, nil, command("CharSetRank", name, rank)) end

    add(list, "Подразделение", "group", function()
        ask("Подразделение: " .. name, function(t) ix.command.Send("CharSetUnit", name, t) end)
    end)

    local mute = sub(list, "Мьют OOC", "comment_delete")

    for _, minutes in ipairs({0, 5, 15, 60}) do
        add(mute, minutes == 0 and "Снять мьют" or minutes .. " мин", nil, command("Mute", name, tostring(minutes)))
    end

    add(list, "Голос вкл/выкл", "sound_mute", command("Gag", name))

    if (isAdmin()) then
        add(list, "Должность", "vcard_edit", function()
            ask("Должность: " .. name, function(t) ix.command.Send("CharSetPosition", name, t) end)
        end)
        add(list, "Позывной", "tag_blue", function()
            ask("Позывной: " .. name, function(t) ix.command.Send("CharSetCallsign", name, t) end)
        end)
        if (ply:GetNetVar("mrpCmd", false)) then
            add(list, "Снять роль CMD", "cross", command("CmdRevoke", name))
        end
    end
end

local function open()
    CloseDermaMenus()

    local character = LocalPlayer():GetCharacter()
    local menu = DermaMenu()
    paintMenu(menu)

    add(menu, "Вызов администратора", "help", function()
        ask("Вызов администратора", function(t) ix.command.Send("CallAdmin", t) end)
    end)
    add(menu, "Объявление", "transmit", function()
        ask("Объявление", function(t) ix.command.Send("Advert", t) end)
    end)
    gap(menu)

    add(menu, "Донат", "cake", function()
        if (M.donateURL != "") then gui.OpenURL(M.donateURL) else ix.util.Notify("Донат пока не настроен") end
    end)
    add(menu, "Бинды", "keyboard", openBinds)
    gap(menu)

    add(menu, "Остановить звуки", "sound_mute", function() RunConsoleCommand("stopsound") end)

    local money = sub(menu, "Рубли", "money")
    add(money, "У вас: " .. ix.currency.Get(character:GetMoney()), "coins", function() end)
    add(money, "Передать тому, на кого смотрю", "money_add", function()
        ask("Сколько передать", function(t) ix.command.Send("GiveMoney", t) end)
    end)
    add(money, "Выбросить", "money_delete", function()
        ask("Сколько выбросить", function(t) ix.command.Send("DropMoney", t) end)
    end)

    local actions = sub(menu, "Действия", "lightning")
    local recog = sub(actions, "Представиться", "user_comment")
    add(recog, "Тому, на кого смотрю", nil, recognize(0))
    add(recog, "Шёпотом рядом", nil, recognize(1))
    add(recog, "В радиусе речи", nil, recognize(2))
    add(recog, "В радиусе крика", nil, recognize(3))
    add(actions, "Предъявить военный билет", "vcard", showID)
    if (isCmd()) then
        local cmd = sub(menu, "Командование", "shield")
        local officers, others = {}, {}

        for _, ply in ipairs(player.GetAll()) do
            if (ply:GetCharacter()) then
                local list = ply:GetNetVar("mrpCmd", false) and officers or others
                list[#list + 1] = ply
            end
        end

        -- сразу при наведении: только те, у кого есть роль CMD
        for _, ply in ipairs(officers) do playerMenu(cmd, ply) end
        if (#officers == 0) then add(cmd, "Никого с ролью CMD нет", nil, function() end) end

        gap(cmd)
        local people = sub(cmd, "Личный состав", "group")
        for _, ply in ipairs(others) do playerMenu(people, ply) end

        if (isAdmin()) then
            local grant = sub(cmd, "Выдать роль CMD", "star")

            for _, ply in ipairs(others) do
                add(grant, ply:Name(), "user", command("CmdGrant", ply:Name()))
            end
        end

        if (isAdmin()) then
            local spawns = sub(cmd, "Точки возрождения", "flag_green")

            add(spawns, "Точка здесь: " .. M.sides.rf.name, nil, command("SpawnRF"))
            add(spawns, "Точка здесь: " .. M.sides.chri.name, nil, command("SpawnCHRI"))
            add(spawns, "Убрать точки рядом", "cross", command("SpawnClear"))
        end
    end

    if (isAdmin()) then
        local admin = sub(menu, "Админ", "wrench")

        for _, ply in ipairs(player.GetAll()) do
            local list = sub(admin, ply:Name(), "user")

            for _, data in ipairs({{"Телепорт к игроку", "AGoto"}, {"Телепорт к себе", "ABring"}, {"Вернуть", "AReturn"},
                {"Вылечить", "AHeal"}, {"Воскресить", "ARespawn"}, {"Заморозить/разморозить", "AFreeze"},
                {"Бессмертие вкл/выкл", "AGod"}, {"Убить", "ASlay"}}) do
                add(list, data[1], nil, command(data[2], ply:Name()))
            end

            add(list, "Кикнуть", "door_out", function()
                ask("Причина кика", function(t) ix.command.Send("AKick", ply:Name(), t) end)
            end)

            if (LocalPlayer():IsSuperAdmin()) then
                add(list, "Выдать админку", "star", command("AdminGrant", ply:Name()))
                add(list, "Снять админку", "cross", command("AdminRevoke", ply:Name()))
            end
        end

        add(admin, "Убрать все тела", "bin", command("AClearBodies"))
        add(admin, "Детали модели", "user_edit", command("ModelEdit"))
    end

    gap(menu)

    local laws = sub(menu, "Законы", "book")
    add(laws, "Правила сервера", "page_white_text", M.ShowRules)

    local about = sub(menu, "Информация", "information")
    add(about, "Мой персонаж", "vcard", info("Персонаж", M.FullName(LocalPlayer())))
    add(about, "Онлайн: " .. player.GetCount(), "group", function() end)

    menu:Open(24, ScrH() * 0.3)
    menu:SetKeyboardInputEnabled(false)
end

hook.Add("OnContextMenuOpen", "mrpPanelContext", function()
    local client = LocalPlayer()
    if (!client:GetCharacter() or !client:Alive()) then return end
    if (client:IsAdmin() and input.IsKeyDown(KEY_LSHIFT)) then return end

    open()
    return false
end)

hook.Add("OnContextMenuClose", "mrpPanelContext", function() CloseDermaMenus() end)
