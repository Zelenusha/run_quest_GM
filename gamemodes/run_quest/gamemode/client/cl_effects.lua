local RQ=RunQuest
local damageUntil=0
hook.Add("HUDPaint","RunQuest.DamageTrigger",function()
    local ply=LocalPlayer(); if not IsValid(ply) then return end
    local health=ply:Health()
    if RQ.PreviousHealth and health<RQ.PreviousHealth then damageUntil=CurTime()+2 end
    RQ.PreviousHealth=health
end)
hook.Add("RenderScreenspaceEffects","RunQuest.Interference",function()
    local s=RQ.ClientState; local c=s.config or {}
    if not c.interference_enabled or (s.phase~="active" and s.phase~="extraction" and s.phase~="withdrawal") then return end
    local effect=s.interference or {}
    local on=c.interference_trigger=="always" or (c.interference_trigger=="damage" and CurTime()<math.max(damageUntil,effect.damageUntil or 0))
    if c.interference_trigger=="near_monster" or c.interference_trigger=="chase" then
        on=c.interference_trigger=="chase" and effect.chase or effect.nearMonster
        for _,target in ipairs(RQ.RadarTargets or {}) do
            if target.kind=="monster" and isvector(target.pos) and target.pos:DistToSqr(LocalPlayer():GetPos())<600^2 then on=true end
        end
        -- NW role gives a local entity fallback without disclosing monster on the radar.
        for _,ply in ipairs(player.GetAll()) do if ply:GetNW2String("rq_role")=="monster" and ply:GetPos():DistToSqr(LocalPlayer():GetPos())<600^2 then on=true end end
    end
    if not on then return end
    local strength=c.interference_strength or 0.25
    cam.Start2D()
    for i=1,math.floor(80*strength) do
        local y=math.random(0,ScrH()); local shade=math.random(50,230)
        surface.SetDrawColor(shade,shade,shade,math.floor(120*strength)); surface.DrawRect(0,y,ScrW(),math.random(1,3))
    end
    cam.End2D()
end)
