-- Контузия: взрывы и стрельба рядом
if (CLIENT) then return end

local M = ix.mrp
util.AddNetworkString("mrpShock")

local function send(client, power, blast)
    net.Start("mrpShock", !blast)
        net.WriteFloat(power)
        net.WriteBool(blast)
    net.Send(client)
end

-- можно вызывать из других аддонов: ix.mrp.Shock(позиция, радиус, сила 0..1)
function M.Shock(position, radius, power)
    for _, client in ipairs(player.GetAll()) do
        if (client:Alive() and client:GetCharacter() and client:GetMoveType() != MOVETYPE_NOCLIP) then
            local distance = client:EyePos():Distance(position)

            if (distance < radius) then
                local trace = util.TraceLine({start = position + Vector(0, 0, 8), endpos = client:EyePos(),
                    mask = MASK_SOLID_BRUSHONLY})

                send(client, power * math.min(1, (1 - distance / radius) * 1.6) * (trace.Hit and 0.5 or 1), true)
            end
        end
    end
end

local explosive = {npc_grenade_frag = true, rpg_missile = true, grenade_ar2 = true}

hook.Add("EntityRemoved", "mrpShock", function(entity)
    if (explosive[entity:GetClass()]) then M.Shock(entity:GetPos(), 700, 1) end
end)

hook.Add("OnEntityCreated", "mrpShock", function(entity)
    timer.Simple(0, function()
        if (IsValid(entity) and entity:GetClass() == "env_explosion") then M.Shock(entity:GetPos(), 700, 1) end
    end)
end)

-- взрывы из сторонних аддонов, задевшие игрока
hook.Add("EntityTakeDamage", "mrpShockDamage", function(entity, damage)
    if (entity:IsPlayer() and entity:Alive() and damage:IsExplosionDamage()) then
        send(entity, math.Clamp(damage:GetDamage() / 60, 0.4, 1), true)
    end
end)

-- пули, пролетевшие рядом, и выстрелы вплотную
hook.Add("EntityFireBullets", "mrpShockBullets", function(shooter, data)
    if (!IsValid(shooter)) then return end

    local owner = shooter:IsWeapon() and shooter:GetOwner() or shooter
    if (!IsValid(owner)) then return end

    -- автоматический огонь: расчёт не чаще 10 раз в секунду на стрелка (иначе просадка тикрейта)
    if ((owner.mrpNextShockCalc or 0) > CurTime()) then return end
    owner.mrpNextShockCalc = CurTime() + 0.1

    local source, direction = data.Src, data.Dir:GetNormalized()
    local trace = util.TraceLine({start = source, endpos = source + direction * math.min(data.Distance or 4000, 4000), filter = owner,
        mask = MASK_SHOT})
    local length = source:Distance(trace.HitPos)

    for _, client in ipairs(player.GetAll()) do
        if (client != owner and client:Alive() and (client.mrpNextShock or 0) < CurTime()) then
            local eyes = client:EyePos()
            local along = math.Clamp((eyes - source):Dot(direction), 0, length)
            local miss = eyes:Distance(source + direction * along)
            local power = 0

            if (miss < 90) then
                power = 0.14
            elseif (eyes:DistToSqr(source) < 160 * 160) then
                power = 0.07
            end

            if (power > 0) then
                client.mrpNextShock = CurTime() + 0.1
                send(client, power, false)
            end
        end
    end
end)
