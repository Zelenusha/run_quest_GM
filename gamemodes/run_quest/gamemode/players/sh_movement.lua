local M={pending=setmetatable({},{__mode="k"})}
RunQuest.Movement=M
local function eligible(ply)
    return ply:GetNW2Bool("rq_bhop_enabled",false) and ply:Alive() and not ply:InVehicle() and
        ply:GetMoveType()==MOVETYPE_WALK and ply:WaterLevel()<2
end
function M.SetupBhop(ply,movement)
    M.pending[ply]=nil
    -- Do not synthesize or release jump. The engine still requires a fresh press.
    if not eligible(ply) or not ply:IsOnGround() or not movement:KeyPressed(IN_JUMP) then return end
    local v=movement:GetVelocity()
    M.pending[ply]={x=v.x,y=v.y,speed=math.sqrt(v.x*v.x+v.y*v.y)}
end
function M.OnJump(ply)
    local candidate=M.pending[ply]
    if candidate then candidate.jumped=true end
end
function M.FinishBhop(ply,movement)
    local candidate=M.pending[ply]
    M.pending[ply]=nil
    if not candidate or not candidate.jumped or not eligible(ply) or ply:IsOnGround() then return end
    local v=movement:GetVelocity()
    local after=math.sqrt(v.x*v.x+v.y*v.y)
    if v.z<=0 or after<1 then return end
    local target=candidate.speed
    local slowdown=ply:GetNW2Float("rq_carry_slowdown",0)
    if slowdown>0 then target=math.min(target,ply:GetRunSpeed()*(1-math.Clamp(slowdown,0,0.9))) end
    if target<=after+0.01 then return end
    -- Keep engine collision losses. Never reintroduce speed into a wall or ceiling.
    local pos=movement:GetOrigin()
    local mins,maxs=ply:GetHull()
    local dt=FrameTime()
    local trace=util.TraceHull({start=Vector(pos.x,pos.y,pos.z+1),
        endpos=Vector(pos.x+candidate.x*dt,pos.y+candidate.y*dt,pos.z+1+v.z*dt),
        mins=mins,maxs=maxs,mask=MASK_PLAYERSOLID,filter=ply})
    if trace.Hit or trace.StartSolid or trace.AllSolid then return end
    movement:SetVelocity(Vector(v.x*target/after,v.y*target/after,v.z))
end
hook.Add("SetupMove","RunQuest.Bhop",M.SetupBhop)
hook.Add("OnPlayerJump","RunQuest.Bhop",M.OnJump)
hook.Add("FinishMove","RunQuest.Bhop",M.FinishBhop)
return M
