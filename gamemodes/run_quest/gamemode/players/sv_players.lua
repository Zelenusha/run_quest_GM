local RQ = RunQuest
RQ.Players = { transitioning = {}, bodies = {}, rescue = {} }
local P = RQ.Players

function P.Spawn(ply, record, rescued)
    if not IsValid(ply) then return end
    P.transitioning[ply] = true
    ply:UnSpectate()
    ply:Spawn()
    P.transitioning[ply] = nil
    if not record.alive then P.Observe(ply); return end
    local point = record.role == "special_forces" and "sf_spawn" or record.role == "monster" and "monster_spawn" or "runner_spawn"
    local position = RQ.Map and RQ.Map.GetPoint(point)
    if rescued and IsValid(P.bodies[record.id]) then position = P.bodies[record.id]:GetPos()+Vector(0,0,10) end
    if position then ply:SetPos(position) end
    if IsValid(P.bodies[record.id]) then P.bodies[record.id]:Remove() end
    P.bodies[record.id] = nil
    ply:StripWeapons()
    ply:StripAmmo()
    ply:SetMaxHealth(100)
    ply:SetHealth(100)
    ply.RQLastHit=nil
    ply:SetWalkSpeed(180)
    ply:SetRunSpeed(300)
    ply:SetNW2String("rq_role", record.role)
    ply:SetNW2Bool("rq_bhop_enabled",record.role~="monster" and RQ.Game.GetState().config.bunnyhop_enabled==true)
    if record.role ~= "monster" and RQ.Items then RQ.Items.GiveLoadout(ply, record.role, RQ.Game.GetState().config) end
    if record.role ~= "monster" and RQ.Game.GetState().config.radar_enabled then ply:Give("weapon_rq_radar") end
end
function P.Observe(ply)
    if not IsValid(ply) then return end
    P.transitioning[ply] = true
    ply:StripWeapons()
    ply:Spectate(OBS_MODE_ROAMING)
    ply:SetMoveType(MOVETYPE_OBSERVER)
    ply:SetNoDraw(true)
    ply:SetNotSolid(true)
    ply:SetNW2String("rq_role", "observer")
    ply:SetNW2Bool("rq_bhop_enabled",false)
    P.transitioning[ply] = nil
end
function P.MakeBody(ply, record)
    if IsValid(P.bodies[record.id]) then P.bodies[record.id]:Remove() end
    local body = ents.Create("prop_ragdoll")
    if not IsValid(body) then return end
    body:SetModel(ply:GetModel())
    body:SetPos(ply:GetPos())
    body:SetAngles(ply:GetAngles())
    body:Spawn()
    body:SetCollisionGroup(COLLISION_GROUP_DEBRIS_TRIGGER)
    body:SetNW2String("rq_rescue_id", record.id)
    P.bodies[record.id] = body
end
function P.Cleanup()
    for _,ply in ipairs(player.GetAll()) do ply:SetNW2Bool("rq_bhop_enabled",false) end
    for _, body in pairs(P.bodies) do if IsValid(body) then body:Remove() end end
    P.bodies, P.rescue = {}, {}
end
function P.EnforceMovement()
    local state=RQ.Game.GetState()
    if not state:IsRunning() then return end
    for _,ply in ipairs(player.GetAll()) do
        local rec=RQ.Game.GetPlayer(ply)
        if rec and rec.alive and (rec.role=="runner" or rec.role=="special_forces") and ply:GetMoveType()==MOVETYPE_NOCLIP then
            ply:SetMoveType(MOVETYPE_WALK)
        end
    end
end
function P.TickRescue(now)
    local state = RQ.Game.GetState()
    if not state:IsRunning() or state.config.death_mode ~= "rescue" then return end
    for id, body in pairs(P.bodies) do
        local target = state.players[id]
        if IsValid(body) and target and not target.alive then
            local chosen
            for _, ply in ipairs(player.GetHumans()) do
                local rec = RQ.Game.GetPlayer(ply)
                if rec and rec.alive and (rec.role == "runner" or rec.role == "special_forces") and ply:Alive() and
                    ply:KeyDown(IN_USE) and ply:GetPos():DistToSqr(body:GetPos()) <= 110*110 then
                    local mode = state.config.rescue_mode
                    local allowed = mode ~= "item" or ply:HasWeapon(state.config.rescue_item)
                    if mode == "safe_zone" then
                        -- Hold USE to escort a body; it remains a server-owned world object.
                        local destination = ply:GetPos()+ply:GetForward()*36+Vector(0,0,16)
                        body:SetPos(destination)
                        local zone = RQ.Map.GetPoint("safe_zone")
                        allowed = zone and body:GetPos():DistToSqr(zone) <= state.config.evacuation_radius^2
                    end
                    if allowed then chosen = ply; break end
                end
            end
            local progress = P.rescue[id]
            if not chosen then P.rescue[id] = nil
            else
                if not progress or progress.ply ~= chosen then progress = {ply=chosen, since=now}; P.rescue[id] = progress end
                if now-progress.since >= state.config.rescue_duration then
                    state:Rescue(id)
                    P.rescue[id] = nil
                end
            end
        end
    end
end

function GM:PlayerInitialSpawn(ply)
    player_manager.SetPlayerClass(ply,"player_default")
    timer.Simple(0, function()
        if not IsValid(ply) or not RQ.Game then return end
        RQ.Game.GetState():AddPlayer(RQ.Game.PlayerId(ply), ply:Nick(), not ply:IsBot())
        RQ.Game.Flush()
        RQ.Game.SendSnapshot(ply)
    end)
end
function GM:PlayerSpawn(ply)
    ply:SetModel(player_manager.TranslatePlayerModel(ply:GetInfo("cl_playermodel")))
    ply:SetupHands()
    ply:SetNoDraw(false)
    ply:SetNotSolid(false)
    ply:SetMoveType(MOVETYPE_WALK)
    if P.transitioning[ply] then return end
    timer.Simple(0, function()
        if not IsValid(ply) then return end
        local rec = RQ.Game.GetPlayer(ply)
        if not rec or not rec.alive then P.Observe(ply) end
    end)
end
function GM:PlayerLoadout() return true end
function GM:PlayerDeathThink() return false end
function GM:PlayerDeath(ply)
    if P.transitioning[ply] or not RQ.Game then return end
    local rec, state = RQ.Game.GetPlayer(ply), RQ.Game.GetState()
    if rec and rec.role == "runner" and state.config.death_mode == "rescue" then P.MakeBody(ply, rec) end
    state:Die(RQ.Game.PlayerId(ply), CurTime())
    RQ.Game.Flush()
end
function GM:PlayerDisconnected(ply)
    if not RQ.Game then return end
    RQ.Game.GetState():RemovePlayer(RQ.Game.PlayerId(ply))
    RQ.Game.Flush()
end
function GM:ShowSpare2(ply)
    if not RQ.Game then return end
    local state=RQ.Game.GetState()
    if state.phase=="waiting" and RQ.Map and RQ.Map.Validate then
        local ok,reason=RQ.Map.Validate(state.config)
        if not ok then RQ.Game.Notice(ply,reason); return end
    end
    RQ.Game.GetState():Ready(RQ.Game.PlayerId(ply), CurTime())
    RQ.Game.Flush()
    RQ.Game.SendSnapshot()
end
function GM:CanPlayerSuicide(ply)
    local rec = RQ.Game and RQ.Game.GetPlayer(ply)
    return rec and rec.alive or false
end
function GM:PlayerCanPickupWeapon(ply)
    local rec = RQ.Game and RQ.Game.GetPlayer(ply)
    return rec and rec.alive and rec.role ~= "monster" or false
end
local function canBuild(ply)
    local state=RQ.Game and RQ.Game.GetState()
    return IsValid(ply) and ply:IsAdmin() and state and not state:IsRunning()
end
function GM:PlayerSpawnProp(ply) return canBuild(ply) end
function GM:PlayerSpawnSENT(ply) return canBuild(ply) end
function GM:PlayerSpawnSWEP(ply) return canBuild(ply) end
function GM:PlayerGiveSWEP(ply) return canBuild(ply) end
function GM:PlayerSpawnNPC(ply) return canBuild(ply) end
function GM:PlayerSpawnVehicle(ply) return canBuild(ply) end
function GM:PlayerSpawnRagdoll(ply) return canBuild(ply) end
function GM:PlayerSpawnEffect(ply) return canBuild(ply) end
function GM:CanProperty(ply) return canBuild(ply) end
function GM:CanDrive(ply) return canBuild(ply) end
function GM:CanTool(ply) return canBuild(ply) end
function GM:PhysgunPickup(ply) return canBuild(ply) end
function GM:PlayerShouldTakeDamage(ply)
    local rec=RQ.Game and RQ.Game.GetPlayer(ply)
    return rec and rec.alive and RQ.Game.GetState():IsRunning() or false
end
