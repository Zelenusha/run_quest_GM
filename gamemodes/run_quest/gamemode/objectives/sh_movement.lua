local function applyCargoMovement(player, movement)
    local fraction = math.Clamp(player:GetNW2Float("rq_carry_slowdown", 0), 0, 0.9)
    if fraction <= 0 then return end
    movement:SetMaxSpeed(movement:GetMaxSpeed() * (1 - fraction))
    movement:SetMaxClientSpeed(movement:GetMaxClientSpeed() * (1 - fraction))
end
hook.Add("SetupMove", "RunQuestCargoMovement", applyCargoMovement)
