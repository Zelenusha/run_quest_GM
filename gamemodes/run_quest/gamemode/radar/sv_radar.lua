RunQuest.Radar={}
local RQ=RunQuest
function RQ.Radar.GetTargets(ply)
    local rec=RQ.Game.GetPlayer(ply)
    local state=RQ.Game.GetState()
    if not state:IsRunning() or not rec or not rec.alive or not ply:HasWeapon("weapon_rq_radar") then return {} end
    local allowed={}
    for _,kind in ipairs(state.config.radar_targets) do allowed[kind]=true end
    local targets=RQ.Objectives.GetTargets()
    local monster=RQ.Monsters.GetEntity()
    if IsValid(monster) then targets[#targets+1]={id="monster",kind="monster",pos=monster:GetPos()} end
    local evac=RQ.Map.GetPoint("evacuation")
    if evac then targets[#targets+1]={id="evacuation",kind="evacuation",pos=evac} end
    local out={}
    for _,target in ipairs(targets) do
        if allowed[target.kind] and not target.completed and target.pos:DistToSqr(ply:GetPos())<=state.config.radar_radius^2 then
            out[#out+1]={id=target.id,kind=target.kind,pos=target.pos}
        end
    end
    return out
end
local nextSend=0
hook.Add("Think","RunQuest.Radar",function()
    if CurTime()<nextSend or not RQ.Game then return end
    nextSend=CurTime()+0.5
    for _,ply in ipairs(player.GetHumans()) do
        if ply:HasWeapon("weapon_rq_radar") then net.Start("rq_radar"); net.WriteTable(RQ.Radar.GetTargets(ply)); net.Send(ply) end
    end
end)
