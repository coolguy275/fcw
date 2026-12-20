function ENT:Initialize()
    self:SetModel("models/props_c17/lockers001a.mdl")
    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetUseType(SIMPLE_USE)

    local physics = self:GetPhysicsObject()
    if (IsValid(physics)) then physics:EnableMotion(false) end
end

function ENT:Use(activator)
    if (!IsValid(activator) or !activator:IsPlayer() or !activator:GetCharacter() or !activator:Alive()) then return end
    if ((activator.mrpNextWardrobe or 0) > CurTime()) then return end
    activator.mrpNextWardrobe = CurTime() + 1

    net.Start("mrpWardrobeOpen")
    net.Send(activator)
end
