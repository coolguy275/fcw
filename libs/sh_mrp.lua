-- Подключается раньше предметов
ix.mrp = ix.mrp or {}
local M = ix.mrp

M.useDistance = 110
M.pickupTime = 0.6      -- сколько секунд держать E, чтобы подобрать предмет
M.bodyLifetime = 120      -- тела удаляются через 2 минуты
M.year = nil            -- например 1995, чтобы в HUD был год сеттинга

-- сторона берётся из фракции (factions/): FACTION.mrpSide = "rf" или "chri"
M.sides = {
    rf   = {name = "Российская Федерация", color = Color(225, 45, 45), armband = Color(255, 255, 255)},
    chri = {name = "Ичкерия", color = Color(40, 165, 55)}
}

-- новые персонажи появляются без вещей
M.kits = {rf = {}, chri = {}}

-- цвет повязок по модели (только у сторон с armband). Модели без записи получают цвет стороны.
-- Сейчас: нечётные номера белые, чётные красные; поменяйте под себя.
M.bandWhite, M.bandRed = Color(255, 255, 255), Color(215, 30, 30)
M.bands = {}

for i = 1, 8 do
    M.bands["models/own_history_ru_" .. i .. ".mdl"] = i % 2 == 1 and M.bandWhite or M.bandRed
end

-- что можно взять в шкафу (uniqueID предметов из items/gear)
M.wardrobe = {
    uniform = {rf = {"mrp_uniform_rf"}, chri = {"mrp_uniform_chri"}},
    armor = {"mrp_6b3", "mrp_6b4", "mrp_6b5", "mrp_6b13"},
    helmet = {"mrp_ssh68"}
}

M.weaponSlots = {primary = "primary", heavy = "heavy", sidearm = "secondary", melee = "melee", grenade = "grenade", medkit = "medkit"}
M.hotkeys = {"primary", "heavy", "secondary", "melee", "grenade", "misc1", "misc2", "misc3", "misc4", "medkit"}

function M.Faction(character)
    return character and ix.faction.indices[character:GetFaction()] or {}
end

function M.Side(client)
    local character = IsValid(client) and client:GetCharacter()
    return M.Faction(character).mrpSide or "rf"
end

function M.Short(character)
    local faction = M.Faction(character)
    local unit = character and character:GetUnit()

    if (unit and unit != "") then return unit end
    return faction.mrpShort or L(faction.name or "")
end

M.infoDistance = 300
M.runBoost = 1.25       -- множитель скорости бега относительно настройки Helix runSpeed (1 - без изменений)

M.skills = {sniper = "Снайперское дело", explosives = "Взрывное дело", machinegun = "Пулемётное дело",
    medic = "Санитарное дело", engineer = "Инженерное дело"}
M.skillOrder = {"sniper", "explosives", "machinegun", "medic", "engineer"}

M.limbs = {head = "Голова", larm = "Левая Рука", rarm = "Правая Рука", lleg = "Левая Нога", rleg = "Правая Нога"}

-- текст вкладки «Правила»: замените на свои
M.rules = [[1.0.1 — Администрация всегда права. Решения администрации обязательны к выполнению.
1.0.2 — Запрещено читерство, взлом, эксплойты и любые сторонние программы, дающие преимущество.
1.0.3 — Запрещены баги и дюпы. Найденный баг — сообщить администрации.
1.0.4 — Уважай других игроков. Оскорбления, травля, токсичность — запрещены.
1.0.5 — Запрещён гриферство и порча чужих построек без согласия владельца.
1.0.6 — Реклама других серверов/проектов запрещена.
1.0.7 — Незнание правил не освобождает от ответственности.
1.0.8 — Администрация вправе изменять правила; актуальная версия — в дискорде/на сайте.

1.2.9 — Персонаж не может знать то, чего не видел или не слышал IC. Информация из Discord, чатов и стримов не существует для персонажа.
1.2.10 — Запрещено «чтение мыслей»: нельзя описывать в /do или /me мысли другого персонажа без его согласия.
1.2.11 — /me и /do используются только для описания действий и окружения. /me — твои действия, /do — результат или состояние мира. Спорить в /do запрещено.
1.2.12 — Запрещён «ноль-РП» вход: персонаж должен иметь историю, цель и мотивацию. Персонаж без предыстории — недопустим.
1.2.13 — Запрещено использование игровых механик вне РП-контекста: телепорт, хил, баффы — только с IC-обоснованием.
1.2.14 — Инициация конфликта: нападающий обязан дать жертве шанс отреагировать (минимум 1-2 действия) и озвучить причину.
1.2.15 — Запрещён «лут-РП»: обыск и мародёрство трупов без отыгровки и IC-причины.
1.2.16 — Речь персонажа должна соответствовать его образу. Запрещено использовать сленг и мемы, не вписывающиеся в лор сервера.
1.2.17 — Запрещено «подглядывание» через стены, текстуры и третье лицо для получения IC-преимущества.
1.2.18 — Персонаж обязан реагировать на боль, ранения и угрозы. Игнорирование урона и страха — нарушение NVFL.
1.2.19 — Запрещены «альт-персонажи» для обхода наказаний, IC-конфликтов или получения выгоды.
1.2.20 — Администрация вправе потребовать обоснование любого IC-действия. Незнание РП-правил не освобождает от ответственности.

Правило 1.3 — Механики, спавн, килл и убийство на ВЧ (Gariss Mod)

1.3.1 — Спавн-килл запрещён: нельзя атаковать игрока в зоне спавна, при выходе с сервера/телепорте и в первые секунды после появления.
1.3.2 — Спавн-кемпинг запрещён: нельзя блокировать выходы со спавна, обстреливать зону появления и удерживать её ради фарма убийств.
1.3.3 — Зоны спавна и безопасные зоны отмечены. Агрессия, ловушки и лут в них запрещены.
1.3.4 — Убийство без отыгровки (RDM) запрещено. Перед атакой нужна веская IC-причина и минимум 1–2 действия на реакцию жертвы.
1.3.5 — Килл без причины (KOS — kill on sight) запрещён. Нельзя убивать «просто так», «для проверки» или «потому что скучно».
1.3.6 — Запрещён «лут-килл»: убийство ради лута без РП-обоснования и отыгровки обыска.
1.3.7 — ВЧ (военная часть/точка конфликта) — зона повышенной опасности. Вход в неё означает согласие на РП-риск, но не отменяет правила RDM/KOS.
1.3.8 — На ВЧ запрещён спавн-килл и кемпинг выходов. Атака допускается только по видимой цели с IC-обоснованием.
1.3.9 — Запрещено использование багов механик для убийства: прострелы через текстуры, невидимость, телепорт-атаки, эксплойты урона.
1.3.10 — Запрещён «респавн-раш»: нельзя возвращаться в бой после смерти для мести в течение установленного времени (по правилам сервера).
1.3.11 — Убийство мирных NPC и актеров.
1.3.12 — Запрещено добивание без отыгровки и без IC-причины. Раненый персонаж должен иметь шанс на RP-исход (плен, допрос, лечение).]]

if (CLIENT) then
    -- RichText: длинный текст не обрезается и прокручивается
    function M.RulesText(parent)
        local text = parent:Add("RichText")
        text.PerformLayout = function(this)
            this:SetFontInternal("mrpLimb")
            this:SetFGColor(color_white)
        end

        for line in (M.rules .. "\n"):gmatch("(.-)\n") do
            text:AppendText(line .. "\n")
        end

        timer.Simple(0, function() if (IsValid(text)) then text:GotoTextStart() end end)
        return text
    end

    function M.ShowRules()
        local frame = vgui.Create("DFrame")
        frame:SetSize(ScrW() * 0.6, ScrH() * 0.7)
        frame:Center()
        frame:SetTitle("Правила сервера")
        frame:MakePopup()
        M.RulesText(frame):Dock(FILL)
    end
end

-- роль cmd: хранится у игрока, выдаёт только админ (/CmdGrant)
function M.IsCmd(client)
    return IsValid(client) and client:GetData("mrpCmd", false) == true
end

function M.HasSkill(character, skill)
    return character and character:GetData("skills", {})[skill] == true
end

function M.Limb(character, limb)
    return character and character:GetData("limbs", {})[limb] or 100
end

local function first(s) return string.match(s or "", "^[%z\1-\127\194-\244][\128-\191]*") end

-- имя персонажа вводится как "Фамилия Имя Отчество"
function M.FullName(client)
    local c = client:GetCharacter()
    local words = string.Explode(" ", c:GetName())
    local name = words[1]

    if (words[2]) then name = name .. " " .. first(words[2]) .. "." .. (words[3] and first(words[3]) .. "." or "") end

    local callsign = c:GetCallsign()
    local text = string.format("%s | %s | %s", M.Short(c), c:GetRank(), name)

    if (callsign and callsign != "") then text = text .. string.format(' "%s"', callsign) end

    return text
end

-- знает ли viewer (игрок) персонажа target (игрока); связано с плагином знакомств Helix
function M.Knows(viewer, target)
    if (viewer == target) then return true end

    local a, b = viewer:GetCharacter(), target:GetCharacter()
    if (!a or !b) then return false end
    if (!a.DoesRecognize) then return true end -- плагин знакомств отключён

    return a:DoesRecognize(b) == true or hook.Run("IsPlayerRecognized", target) == true
end

function M.SlotOf(item)
    if (item.isWeapon) then return M.weaponSlots[item.weaponCategory] end
    return item.mrpSlot
end

-- slot -> предмет (только основной инвентарь)
function M.Equipped(inventory)
    local out = {}
    if (!inventory) then return out end

    for item in inventory:Iter() do
        if (item:GetData("equip") and M.SlotOf(item)) then out[M.SlotOf(item)] = item end
        if (item:GetData("quick")) then out[item:GetData("quick")] = item end
    end

    return out
end

-- на клиенте экипировка пересчитывается не чаще раза за кадр
if (CLIENT) then
    local equipped, cache, frame = M.Equipped, {}, -1

    function M.Equipped(inventory)
        if (!inventory) then return {} end
        if (frame != FrameNumber()) then frame, cache = FrameNumber(), {} end

        cache[inventory] = cache[inventory] or equipped(inventory)
        return cache[inventory]
    end
end

-- поиск моделей жилетов: папка models/ просматривается один раз, а не для каждого предмета
M.placeholderVest = "models/props_c17/suitcase_passenger_physics.mdl"

local vests

local function scan(folder, depth)
    local files, folders = file.Find(folder .. "/*", "GAME")

    for _, f in ipairs(files or {}) do
        local name = string.lower(f)
        if (name:sub(1, 5) == "vest_" and name:sub(-4) == ".mdl") then vests[name] = folder .. "/" .. f end
    end

    if (depth >= 4) then return end

    for _, sub in ipairs(folders or {}) do scan(folder .. "/" .. sub, depth + 1) end
end

function M.VestModel(id)
    if (!vests) then
        vests = {}
        scan("models", 0)
    end

    return vests["vest_" .. id .. "_1.mdl"] or vests["vest_6b13_1.mdl"] or M.placeholderVest
end

-- общая экипировка: и для обычного снаряжения, и для рюкзаков
function M.SetupGear(ITEM)
    function ITEM:GetModel()
        return self:GetData("model", self.model)
    end

    function ITEM:Unequip(client)
        self:SetData("equip", nil)

        local character = IsValid(client) and client:GetCharacter()

        if (character and self.playermodel and character:GetData("mrpBaseModel")) then
            character:SetModel(character:GetData("mrpBaseModel"))
            character:SetData("mrpBaseModel", nil)
            client:SetupHands()
        end
    end

    ITEM.functions.Equip = {
        name = "equip", icon = "icon16/tick.png",
        OnRun = function(item)
            local client = item.player
            local character = client:GetCharacter()

            if (M.Equipped(character:GetInventory())[item.mrpSlot]) then
                client:Notify("Этот слот уже занят")
                return false
            end

            item:SetData("equip", true)

            if (item.playermodel and !M.SameSideModel(character:GetModel(), item.playermodel)) then
                character:SetData("mrpBaseModel", character:GetModel())
                character:SetModel(item.playermodel)
                client:SetupHands()
            end

            return false
        end,
        OnCanRun = function(item)
            return !IsValid(item.entity) and IsValid(item.player) and !item:GetData("equip")
                and hook.Run("CanPlayerEquipItem", item.player, item) != false
        end
    }

    ITEM.functions.EquipUn = {
        name = "unequip", icon = "icon16/cross.png",
        OnRun = function(item)
            item:Unequip(item.player)
            return false
        end,
        OnCanRun = function(item)
            return !IsValid(item.entity) and IsValid(item.player) and item:GetData("equip") == true
        end
    }

    ITEM:Hook("drop", function(item)
        if (item:GetData("equip")) then item:Unequip(item:GetOwner() or item.player) end
    end)

    local canTransfer = ITEM.CanTransfer

    function ITEM:CanTransfer(oldInventory, newInventory)
        if (newInventory and newInventory != oldInventory and self:GetData("equip")) then return false end
        if (canTransfer) then return canTransfer(self, oldInventory, newInventory) end
        return true
    end

    if (CLIENT) then
        function ITEM:PaintOver(item, w, h)
            if (item:GetData("equip")) then
                surface.SetDrawColor(110, 255, 110, 100)
                surface.DrawRect(w - 14, h - 14, 8, 8)
            end
        end

        function ITEM:PopulateTooltip(tooltip)
            local row = tooltip:AddRow("mrp")
            local text = self.description

            if (self.durability) then
                text = text .. string.format("\nПрочность: %d/%d", self:GetData("dur", self.durability), self.durability)
            end

            row:SetText(text)
            row:SizeToContents()
        end
    end
end

-- здоровье восполняется постепенно, чтобы было видно, как растёт зелёная полоса
function M.HealOverTime(client, amount, duration)
    local character = client:GetCharacter()
    local name = "mrpHeal" .. client:EntIndex()
    -- если предыдущее лечение ещё идёт, его остаток не теряется
    local left = math.floor(amount) + (timer.Exists(name) and client.mrpHealLeft or 0)
    left = math.min(left, client:GetMaxHealth() - client:Health())
    if (left <= 0) then return end

    client.mrpHealLeft = left

    timer.Create(name, (duration or 3) / left, left, function()
        if (!IsValid(client) or !client:Alive() or client:GetCharacter() != character) then
            timer.Remove(name)
            return
        end

        client.mrpHealLeft = client.mrpHealLeft - 1
        client:SetHealth(math.min(client:GetMaxHealth(), client:Health() + 1))
    end)
end

-- валюта: рубли с правильными окончаниями
function ix.currency.Get(amount)
    local tens, ones = math.floor(amount) % 100, math.floor(amount) % 10
    local word = "рублей"

    if (ones == 1 and tens != 11) then
        word = "рубль"
    elseif (ones >= 2 and ones <= 4 and (tens < 12 or tens > 14)) then
        word = "рубля"
    end

    return amount .. " " .. word
end
