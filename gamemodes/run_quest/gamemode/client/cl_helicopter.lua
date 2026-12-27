local RQ=RunQuest
local helicopter,departure
local function remove() if IsValid(helicopter) then helicopter:Remove() end; helicopter=nil end
hook.Add("RunQuestSnapshot","RunQuest.Helicopter",function(s)
    local running=s.phase=="active" or s.phase=="extraction" or s.phase=="withdrawal"
    if running and s.evacuation and isvector(s.evacuation.position) then
        departure=nil
        if not IsValid(helicopter) then helicopter=ClientsideModel("models/combine_helicopter.mdl",RENDERGROUP_OPAQUE) end
    elseif s.phase=="ended" and s.reason=="deadline" and IsValid(helicopter) then departure=departure or CurTime()
    else remove(); departure=nil end
end)
hook.Add("Think","RunQuest.HelicopterPosition",function()
    if not IsValid(helicopter) then return end
    local e=RQ.ClientState.evacuation
    if not e or not isvector(e.position) then remove(); return end
    local t=CurTime()*0.15; local base=e.position
    local pos=base+Vector(math.cos(t)*220,math.sin(t)*220,420)
    if departure then
        local dt=CurTime()-departure
        pos=base+Vector(220+dt*350,0,420+dt*100)
        if dt>5 then remove(); return end
    end
    helicopter:SetPos(pos); helicopter:SetAngles(Angle(0,math.deg(t)+90,0))
end)
hook.Add("CalcView","RunQuest.DepartureCamera",function(ply,pos,angles,fov)
    if not departure or not IsValid(helicopter) then return end
    local target=helicopter:GetPos()
    local origin=target+Vector(-600,-600,80)
    return {origin=origin,angles=(target-origin):Angle(),fov=fov,drawviewer=true}
end)
hook.Add("ShutDown","RunQuest.HelicopterCleanup",remove)
