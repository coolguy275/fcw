if (CLIENT) then return end

local M = ix.mrp

-- Стандартный плагин Helix stamina считает ту же переменную "stm" (свой таймер на игрока и SetupMove): отключаем его.
hook.Add("InitializedPlugins", "mrpOwnStamina", function()
    local other = ix.plugin.list and ix.plugin.list.stamina

    if (other) then
        other.PostPlayerLoadout = nil
        other.SetupMove = nil
        other.PlayerTick = nil
    end
end)

local DRAIN = 11      -- в секунду при беге (с нулевой выносливостью)
local JUMP_COST = 8   -- за один прыжок
local REGEN_WALK = 7  -- в секунду при ходьбе (расход при ходьбе не идёт)
local REGEN_IDLE = 13 -- в секунду на месте
local RECOVER_AT = 20 -- после полного истощения бежать и прыгать можно, когда стамина вернулась до этого значения
local STEP = 0.2

-- скорость бега: настройка Helix runSpeed * M.runBoost (ранения ног и усталость режут её в sh_health.lua)
local function applyRunSpeed(client)
    local target = math.floor(ix.config.Get("runSpeed", 235) * (M.runBoost or 1))

    if (client:GetRunSpeed() != target) then client:SetRunSpeed(target) end
end

hook.Add("PostPlayerLoadout", "mrpRunSpeed", applyRunSpeed)

local function setStamina(client, value)
    value = math.Clamp(value, 0, 100)

    if (math.abs(value - client:GetLocalVar("stm", 100)) >= 0.5 or value == 0 or value == 100) then
        client:SetLocalVar("stm", math.Round(value, 1))
    end

    local tired = client:GetLocalVar("mrpTired", false)

    if (!tired and value <= 0) then
        client:SetLocalVar("mrpTired", true)
    elseif (tired and value >= RECOVER_AT) then
        client:SetLocalVar("mrpTired", false)
    end
end

timer.Create("mrpStamina", STEP, 0, function()
    for _, client in ipairs(player.GetAll()) do
        local character = client:GetCharacter()

        if (character and client:Alive() and client:GetMoveType() == MOVETYPE_WALK) then
            applyRunSpeed(client) -- другие плагины и смена настройки сбрасывают скорость

            -- таймер стандартной стамины Helix, если он успел создаться
            local legacy = "ixStam" .. client:SteamID()
            if (timer.Exists(legacy)) then timer.Remove(legacy) end

            local stamina = client:GetLocalVar("stm", 100)
            local speed = client:GetVelocity():Length2D()
            local running = !client:GetLocalVar("mrpTired", false) and client:KeyDown(IN_SPEED)
                and client:OnGround() and speed > client:GetWalkSpeed() + 10

            if (running) then
                -- выносливость персонажа замедляет расход
                local endurance = math.Clamp(character:GetAttribute("end", 0), 0, 100)
                stamina = stamina - DRAIN * (1 - endurance / 200) * STEP
            elseif (speed > 10) then
                stamina = stamina + REGEN_WALK * STEP
            else
                stamina = stamina + REGEN_IDLE * STEP
            end

            setStamina(client, stamina)
        end
    end
end)

-- прыжок тратит стамину
hook.Add("KeyPress", "mrpStaminaJump", function(client, key)
    if (key != IN_JUMP or !client:Alive() or !client:GetCharacter() or !client:OnGround()
        or client:GetMoveType() != MOVETYPE_WALK or client:GetLocalVar("mrpTired", false)) then return end

    setStamina(client, client:GetLocalVar("stm", 100) - JUMP_COST)
end)

hook.Add("PlayerSpawn", "mrpStaminaReset", function(client)
    client:SetLocalVar("stm", 100)
    client:SetLocalVar("mrpTired", false)
end)
