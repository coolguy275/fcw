-- Травмы частей тела и их последствия, статистика персонажа
local PLUGIN = PLUGIN
local M = ix.mrp

-- раненые ноги замедляют (считается одинаково на сервере и у игрока)
hook.Add("SetupMove", "mrpLegs", function(client, move)
    local character = client:GetCharacter()
    if (!character or client:GetMoveType() != MOVETYPE_WALK) then return end

    local worst = math.min(M.Limb(character, "lleg"), M.Limb(character, "rleg"))

    if (worst < 70) then
        local speed = move:GetMaxClientSpeed() * (worst < 30 and 0.5 or 0.75)
        move:SetMaxClientSpeed(speed)
        move:SetMaxSpeed(speed)
    end
end)

-- стамина кончилась: бежать нельзя, пока она не восстановится (расход считает sv_stamina.lua)
hook.Add("SetupMove", "mrpTired", function(client, move)
    if (!client:GetCharacter() or client:GetMoveType() != MOVETYPE_WALK) then return end

    if (client:GetLocalVar("mrpTired", false)) then
        local speed = math.min(move:GetMaxClientSpeed(), client:GetWalkSpeed())
        move:SetMaxClientSpeed(speed)
        move:SetMaxSpeed(speed)
        move:SetButtons(bit.band(move:GetButtons(), bit.bnot(IN_JUMP)))
    end
end)

if (CLIENT) then
    -- ушиб головы или рук: прицел «плавает»
    hook.Add("CreateMove", "mrpSway", function(command)
        local client = LocalPlayer()
        local character = IsValid(client) and client:GetCharacter()
        if (!character or !client:Alive() or vgui.CursorVisible()) then return end

        local head = 100 - M.Limb(character, "head")
        local arms = 100 - math.min(M.Limb(character, "larm"), M.Limb(character, "rarm"))
        local power = (head > 30 and head / 100 or 0) + (arms > 30 and arms / 150 or 0)
        if (power <= 0) then return end

        local angles, t = command:GetViewAngles(), CurTime()
        angles.p = angles.p + math.sin(t * 1.7) * power * FrameTime() * 2.5
        angles.y = angles.y + math.cos(t * 1.1) * power * FrameTime() * 3
        command:SetViewAngles(angles)
    end)

    return
end

local groups = {
    [HITGROUP_HEAD] = "head", [HITGROUP_LEFTARM] = "larm", [HITGROUP_RIGHTARM] = "rarm",
    [HITGROUP_LEFTLEG] = "lleg", [HITGROUP_RIGHTLEG] = "rleg"
}

local function injure(client, list, amount)
    local character = client:GetCharacter()
    if (!character or amount <= 0) then return end

    local limbs = table.Copy(character:GetData("limbs", {}))

    for _, limb in ipairs(list) do
        limbs[limb] = math.max(0, math.floor((limbs[limb] or 100) - amount))
    end

    character:SetData("limbs", limbs)
end

-- после брони: урон берётся уже уменьшенный
hook.Add("PostEntityTakeDamage", "mrpLimbs", function(client, damage, took)
    if (!took or !client:IsPlayer() or !client:Alive()) then return end

    if (damage:IsFallDamage()) then
        injure(client, {"lleg", "rleg"}, damage:GetDamage() * 2)
    elseif (damage:IsBulletDamage()) then
        local limb = groups[client:LastHitGroup()]
        if (limb) then injure(client, {limb}, damage:GetDamage() * 1.5) end
    elseif (damage:IsExplosionDamage()) then
        injure(client, {"head"}, damage:GetDamage() * 0.6)
    end
end)

function PLUGIN:PlayerDeath(client, inflictor, attacker)
    local character = client:GetCharacter()
    if (!character) then return end

    character:SetData("deaths", character:GetData("deaths", 0) + 1)
    character:SetData("limbs", {})

    local killer = IsValid(attacker) and attacker:IsPlayer() and attacker != client and attacker:GetCharacter()
    if (killer) then killer:SetData("kills", killer:GetData("kills", 0) + 1) end
end

timer.Create("mrpPlayed", 60, 0, function()
    for _, client in ipairs(player.GetAll()) do
        local character = client:GetCharacter()
        if (character) then character:SetData("played", character:GetData("played", 0) + 1) end -- минуты
    end
end)
