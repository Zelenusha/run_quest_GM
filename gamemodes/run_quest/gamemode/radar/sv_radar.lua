RunQuest.Radar={}
local RQ=RunQuest
function RQ.Radar.GetTargets(ply)
    local rec=RQ.Game.GetPlayer(ply)
    local state=RQ.Game.GetState()
    if not state:IsRunning() or not rec or not rec.alive or not ply:HasWeapon("weapon_rq_radar") then return {},"inactive" end
    if not RQ.Objectives.config then return {},"objectives_unavailable" end
    local allowed={}
    for _,kind in ipairs(state.config.radar_targets or {}) do allowed[kind]=true end
    local targets=RQ.Objectives.GetTargets()
    local monster=RQ.Monsters.GetEntity()
    if IsValid(monster) then targets[#targets+1]={id="monster",kind="monster",pos=monster:GetPos()} end
    local evac=RQ.Map.GetPoint("evacuation")
    if evac then targets[#targets+1]={id="evacuation",kind="evacuation",pos=evac} end
    local out={}
    local origin=ply:GetPos()
    local radiusSqr=(state.config.radar_radius or 2000)^2
    for _,target in ipairs(targets) do
        if allowed[target.kind] and not target.completed and isvector(target.pos) and target.pos:DistToSqr(origin)<=radiusSqr then
            local entry={id=target.id,kind=target.kind}
            if state.config.radar_mode=="direction" then
                entry.bearing=RQ.RadarMath.Bearing(target.pos.x-origin.x,target.pos.y-origin.y)
            else
                entry.pos=target.pos
            end
            out[#out+1]=entry
        end
    end
    return out,#out>0 and "ok" or "empty"
end
local nextSend=0
hook.Add("Think","RunQuest.Radar",function()
    if CurTime()<nextSend or not RQ.Game then return end
    nextSend=CurTime()+0.5
    local state=RQ.Game.GetState()
    for _,ply in ipairs(player.GetHumans()) do
        if ply:HasWeapon("weapon_rq_radar") then
            local ok,targets,status=pcall(RQ.Radar.GetTargets,ply)
            if not ok then RQ.Game.RecordError("radar_targets",targets); targets,status={},"error" end
            net.Start("rq_radar")
            net.WriteTable({roundId=state.roundId,mode=state.config.radar_mode or "position",targets=targets,status=status})
            net.Send(ply)
        end
    end
end)
