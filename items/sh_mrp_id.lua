ITEM.name = "Военный билет"
ITEM.description = "Документ военнослужащего."
ITEM.category = "Документы"
ITEM.model = "models/props_lab/clipboard.mdl"

function ITEM:GetDescription()
    return self.description .. " Владелец: " .. self:GetData("owner", "неизвестен")
end

ITEM.functions.Show = {
    name = "Предъявить", icon = "icon16/vcard.png",
    OnRun = function(item)
        local client = item.player
        local target = client:GetEyeTrace().Entity
        local text = "Военный билет: " .. item:GetData("owner", "неизвестен")

        client:Notify(text)

        if (IsValid(target) and target:IsPlayer() and target:GetPos():DistToSqr(client:GetPos()) < 110 * 110) then
            target:Notify(text)
        end

        return false
    end,
    OnCanRun = function(item) return !IsValid(item.entity) end
}
