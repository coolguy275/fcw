-- Рация «в руках». Выдаётся автоматически, пока в инвентаре есть mrp_radio (sv_weapons.lua).
SWEP.PrintName = "Рация Р-159"
SWEP.Slot = 0
SWEP.Spawnable = false
SWEP.HoldType = "slam"
SWEP.ViewModel = "models/weapons/c_slam.mdl"
SWEP.WorldModel = ""
SWEP.DrawAmmo = false

SWEP.Primary = {ClipSize = -1, DefaultClip = -1, Automatic = false, Ammo = "none"}
SWEP.Secondary = {ClipSize = -1, DefaultClip = -1, Automatic = false, Ammo = "none"}

function SWEP:Initialize()
    self:SetHoldType(self.HoldType)
end

function SWEP:PrimaryAttack() end
function SWEP:SecondaryAttack() end
function SWEP:DrawWorldModel() end

if (CLIENT) then
    local prop

    -- вместо viewmodel рисуется сама рация справа внизу
    function SWEP:PreDrawViewModel(viewModel, weapon, client)
        if (!IsValid(prop)) then
            prop = ClientsideModel("models/props_lab/citizenradio.mdl")
            prop:SetNoDraw(true)
            prop:SetModelScale(0.3)
        end

        local angles = EyeAngles()
        local position = EyePos() + angles:Forward() * 18 + angles:Right() * 7 - angles:Up() * 8
        angles:RotateAroundAxis(angles:Up(), 180)

        prop:SetPos(position)
        prop:SetAngles(angles)
        prop:SetupBones()
        prop:DrawModel()

        return true
    end
end
