local RQ = RunQuest
local previous=RQ.Game
local G = { entities={}, monsterEntities={}, evacuation={}, nextSnapshot=0, nextTick=0, pendingCatalog={} }
if previous then
    G.monsterEntities=previous.monsterEntities or {}
    G.evacuation=previous.evacuation or {}
    G.startedId=previous.startedId
    G.lastError=previous.lastError
end
RQ.Game = G
local config = RQ.Config.Get() or RQ.Schema.Defaults()
local state = previous and previous.GetState() or RQ.Round.new(config)
setmetatable(state,RQ.Round)
for _, name in ipairs({"rq_snapshot", "rq_action", "rq_notice", "rq_puzzle_open", "rq_puzzle_result", "rq_radar", "rq_lightmap", "rq_catalog", "rq_cargo_feedback"}) do util.AddNetworkString(name) end
function G.PlayerId(ply) return ply:IsBot() and ("bot:"..ply:UserID()) or ply:SteamID64() end
function G.GetState() return state end
function G.GetPlayer(ply) return IsValid(ply) and state.players[G.PlayerId(ply)] or nil end
function G.GetEntity(id)
    for _, ply in ipairs(player.GetAll()) do if G.PlayerId(ply) == id then return ply end end
end
function G.IsTransitioning(ply) return RQ.Players.transitioning[ply] == true or G.cleaning == true end
function G.RegisterMonsterEntity(ent) if IsValid(ent) then G.monsterEntities[ent] = true end end
function G.IsMonsterEntity(ent)
    local visited={}
    while IsValid(ent) and not visited[ent] do
        visited[ent]=true
        if G.monsterEntities[ent] then return true end
        if ent:IsPlayer() then local p=G.GetPlayer(ent); return p and p.role=="monster" or false end
        if ent.IsWorld and ent:IsWorld() then return false end
        ent=ent.GetOwner and ent:GetOwner() or nil
    end
    return false
end
function G.Notice(ply, message)
    if not message then return end
    print("[Run Quest] "..tostring(message))
    net.Start("rq_notice"); net.WriteTable({message=tostring(message)})
    if IsValid(ply) then net.Send(ply) else net.Broadcast() end
end
function G.RecordError(where,message)
    G.lastError={where=where,message=tostring(message),roundId=state.roundId,phase=state.phase,map=game.GetMap()}
    if (G.nextErrorLog or 0)>CurTime() then return end
    G.nextErrorLog=CurTime()+3
    file.CreateDir("run_quest")
    file.Write("run_quest/last_error.txt",util.TableToJSON(G.lastError,true) or tostring(message))
    ErrorNoHalt("[Run Quest] "..where..": "..tostring(message).."\n")
end
function G.Try(where,fn)
    local ok,result=xpcall(fn,debug.traceback)
    if not ok then pcall(G.RecordError,where,result) end
    return ok,result
end
local function safe(module, method, ...)
    if not module or not module[method] then return true end
    local ok, a, b = pcall(module[method], ...)
    if not ok then G.RecordError(method,a); G.Notice(nil, method..": "..tostring(a)); return false end
    if a == false then G.Notice(nil, b or (method..": ошибка")) end
    return a, b
end
function G.Cleanup()
    G.cleaning = true
    G.Try("cleanup",function()
        safe(RQ.Monsters, "Cleanup")
        safe(RQ.Objectives, "Cleanup")
        safe(RQ.Items, "CleanupWorld")
        safe(RQ.Map, "CleanupRound")
        safe(RQ.Environment, "Restore")
        RQ.Players.Cleanup()
    end)
    G.monsterEntities, G.evacuation = {}, {}
    G.cleaning = nil
end
local function applyEvents()
    local pending = {}
    for _, event in ipairs(state:DrainEvents()) do
        if event.type == "role_changed" or event.type == "player_respawn" then
            local info = pending[event.playerId] or {}
            info.rescued = info.rescued or event.rescued
            info.respawn = info.respawn or event.type == "player_respawn"
            pending[event.playerId] = info
        elseif event.type == "round_started" then
            G.Cleanup()
            safe(RQ.Map, "PrepareRound", state.config)
            safe(RQ.Environment, "Apply", state.config.lighting)
        elseif event.type == "notice" then G.Notice(G.GetEntity(event.playerId), event.message)
        elseif event.type == "round_ended" then
            G.Cleanup()
            for _,ply in ipairs(player.GetAll()) do RQ.Players.Observe(ply) end
        end
        hook.Run("RunQuestEvent", event)
    end
    for id, info in pairs(pending) do
        local ply, rec = G.GetEntity(id), state.players[id]
        if IsValid(ply) then
            if rec and rec.alive and state:IsRunning() then
                RQ.Players.Spawn(ply, rec, info.rescued)
                if rec.role == "monster" and info.respawn then safe(RQ.Monsters, "Respawn", state.config, ply) end
            else RQ.Players.Observe(ply) end
        end
    end
    if state:IsRunning() and G.startedId ~= state.roundId then
        G.startedId = state.roundId
        safe(RQ.Monsters, "Start", state.config, G.GetEntity(state.monsterId))
        safe(RQ.Items, "SpawnWorld", state.config, RQ.Map and RQ.Map.GetLayout())
        safe(RQ.Objectives, "Start", state.config)
    end
end
function G.Flush()
    if G.flushing then return end
    G.flushing=true
    G.Try("round_events",applyEvents)
    G.flushing=nil
end
function G.ObjectivesComplete() state:CompleteObjectives(); G.Flush(); G.SendSnapshot() end
function G.Escape(ply)
    local ok = state:Escape(G.PlayerId(ply))
    G.evacuation[G.PlayerId(ply)] = nil
    G.Flush()
    return ok
end
function G.MonsterDied()
    if not state:IsRunning() then return end
    if state.monsterId then state:Die(state.monsterId, CurTime())
    elseif state.config.monster_death == "respawn" then
        G.aiRespawn = {at=CurTime()+state.config.monster_respawn_delay, roundId=state.roundId}
    else state:Finish("monster_killed", false) end
    G.Flush()
end
function G.ApplyRunnerHit(ply, source, amount)
    local rec = G.GetPlayer(ply)
    if not rec or rec.role ~= "runner" or not rec.alive or not state:IsRunning() then return false end
    local now = CurTime()
    if ply.RQLastHit and now-ply.RQLastHit < 0.15 then return false end
    ply.RQLastHit = now
    ply.RQDamageUntil=now+2
    local killed = state:Hit(rec.id, now)
    if killed and ply:Alive() then
        -- State was already advanced; PlayerDeath must still create a rescue body.
        ply:Kill()
    elseif ply:Alive() then ply:SetHealth(ply:GetMaxHealth()) end
    G.Flush()
    return killed
end
hook.Add("EntityTakeDamage", "RunQuest.MonsterDamage", function(target, damage)
    if G.cleaning or not state:IsRunning() then return end
    local attacker, inflictor = damage:GetAttacker(), damage:GetInflictor()
    if target:IsPlayer() then
        local p = G.GetPlayer(target)
        if p and p.role == "runner" and (G.IsMonsterEntity(attacker) or G.IsMonsterEntity(inflictor)) then
            damage:SetDamage(0)
            G.ApplyRunnerHit(target, attacker, 1)
            return true
        end
        if p and p.role ~= "monster" and IsValid(attacker) and attacker:IsPlayer() and not G.IsMonsterEntity(attacker) then
            damage:SetDamage(0); return true -- Prototype: no friendly fire.
        end
    end
end)
function G.GetSnapshot(ply)
    local players = {}
    for _, p in pairs(state.players) do players[#players+1] = RQ.Schema.Copy(p) end
    table.sort(players,function(a,b) return a.id < b.id end)
    local pos=RQ.Map and RQ.Map.GetPoint("evacuation")
    local snapshot={roundId=state.roundId,phase=state.phase,enabled=state.enabled,deadline=state.deadline,
        now=CurTime(),reason=state.reason,players=players,selfId=IsValid(ply) and G.PlayerId(ply) or nil,
        config=state:IsRunning() and state.config or (RQ.Config.Get() or state.config),
        objectives=RQ.Objectives and RQ.Objectives.GetSnapshot(ply) or {},
        evacuation={position=pos,duration=state.config.evacuation_duration,progress=0},
        monster=RQ.Monsters and RQ.Monsters.GetStatus and RQ.Monsters.GetStatus() or {}}
    local monster=RQ.Monsters and RQ.Monsters.GetEntity()
    if IsValid(ply) and IsValid(monster) then
        local near=monster:GetPos():DistToSqr(ply:GetPos())<600^2
        snapshot.interference={nearMonster=near,chase=near and monster:Visible(ply),damageUntil=ply.RQDamageUntil or 0}
    end
    if IsValid(ply) then
        local since=G.evacuation[G.PlayerId(ply)]
        snapshot.evacuation.progress=since and math.min(CurTime()-since,state.config.evacuation_duration) or 0
    end
    return snapshot
end
local catalogSerial=0
function G.SendCatalog(ply,pillNames)
    if not IsValid(ply) or not ply:IsAdmin() then return end
    if (ply.RQNextCatalog or 0)>CurTime() then return end
    ply.RQNextCatalog=CurTime()+2
    local catalog=RQ.Items and RQ.Items.GetCatalog() or {}
    catalog.providers=RQ.Monsters and RQ.Monsters.GetProviders(pillNames) or {}
    catalog.presets=RQ.Config.ListPresets()
    local packed=util.Compress(util.TableToJSON(catalog,false) or "{}")
    if not packed or #packed>4*1024*1024 then G.Notice(ply,"Каталог слишком велик"); return end
    catalogSerial=catalogSerial+1
    local total=math.ceil(#packed/60000)
    for index=1,total do
        local chunk=packed:sub((index-1)*60000+1,index*60000)
        net.Start("rq_catalog"); net.WriteUInt(catalogSerial,32); net.WriteUInt(index,16); net.WriteUInt(total,16)
        net.WriteUInt(#chunk,16); net.WriteData(chunk,#chunk); net.Send(ply)
    end
end
function G.SendSnapshot(ply)
    local recipients=IsValid(ply) and {ply} or player.GetHumans()
    for _, target in ipairs(recipients) do
        net.Start("rq_snapshot"); net.WriteTable(G.GetSnapshot(target)); net.Send(target)
    end
end
function G.Enable(ply,draft)
    if state:IsRunning() then return false, "Раунд уже идёт" end
    if draft~=nil then
        local ok,err=RQ.Config.Apply(draft)
        if not ok then return false,err end
    end
    local conf, err=RQ.Config.Get()
    if not conf then return false, err end
    local provider,reason=RQ.Monsters.Resolve(conf.monster_provider,conf.monster_control)
    if not provider then return false,reason end
    G.Cleanup()
    local ok, why=safe(RQ.Map,"PrepareRound",conf)
    if ok == false then return false,why or "Ошибка расстановки" end
    if RQ.Map and RQ.Map.Validate then
        ok,why=RQ.Map.Validate(conf)
        if not ok then return false,why end
    end
    state.config=conf
    state:Enable()
    G.Flush(); G.SendSnapshot()
    return true,"Подготовка завершена. Каждый игрок должен нажать F4. Минимум: 2 человека."
end
local function admin(ply) return not IsValid(ply) or ply:IsAdmin() end
concommand.Add("rq_enable",function(ply)
    if not admin(ply) then return end
    local _,message=G.Enable(ply); G.Notice(IsValid(ply) and ply or nil,message)
end)
concommand.Add("rq_stop",function(ply)
    if not admin(ply) then return end
    if state:IsRunning() then state:Finish("admin_stopped",false); G.Flush() else G.Cleanup() end
    state.enabled=false; state:SetPhase("preparation","admin_stopped"); G.Flush(); G.SendSnapshot()
end)
concommand.Add("rq_debug_state",function(ply)
    if not admin(ply) then return end
    local p=G.GetPlayer(ply)
    local report={map=game.GetMap(),phase=state.phase,roundId=state.roundId,role=p and p.role,
        recordedAlive=p and p.alive,entityAlive=IsValid(ply) and ply:Alive(),
        moveType=IsValid(ply) and ply:GetMoveType(),objectivesReady=RQ.Objectives and RQ.Objectives.config~=nil,
        lastError=G.lastError}
    local ok,snapshot=pcall(RQ.Objectives.GetSnapshot,ply)
    if ok then report.objectives=snapshot else report.objectivesError=tostring(snapshot) end
    local text=util.TableToJSON(report,true) or "Run Quest: diagnostic encoding failed"
    if IsValid(ply) then ply:PrintMessage(HUD_PRINTCONSOLE,text.."\n") else print(text) end
end)
net.Receive("rq_action",function(bits,ply)
    if bits > 262144 then return end
    local now=CurTime()
    if (ply.RQNextAction or 0)>now then return end
    ply.RQNextAction=now+0.08
    local data=net.ReadTable()
    if type(data)~="table" or type(data.action)~="string" then return end
    if data.action=="request_snapshot" then G.SendSnapshot(ply); return end
    local adminAction=({config_apply=true,preset_save=true,preset_load=true,request_catalog=true,round_enable=true,round_stop=true,monster_invulnerable=true})[data.action]
    if adminAction then
        if not ply:IsAdmin() then return end
        local ok,message
        if data.action=="request_catalog" then G.SendCatalog(ply,data.pillNames)
        elseif data.action=="monster_invulnerable" and type(data.enabled)=="boolean" then
            ok,message=safe(RQ.Monsters,"SetInvulnerable",data.enabled)
        elseif data.action=="round_stop" then ply:ConCommand("rq_stop")
        elseif state:IsRunning() then message="Настройки меняются между раундами"
        elseif data.action=="config_apply" then ok,message=RQ.Config.Apply(data.settings)
        elseif data.action=="preset_save" then ok,message=RQ.Config.SavePreset(data.name,data.settings)
        elseif data.action=="preset_load" then ok,message=RQ.Config.LoadPreset(data.name)
        elseif data.action=="round_enable" then ok,message=G.Enable(ply,data.settings) end
        if ok and (data.action=="config_apply" or data.action=="preset_load" or (data.action=="preset_save" and data.settings~=nil)) and state.phase=="waiting" then
            state.enabled=false
            for _,p in pairs(state.players) do p.ready=false end
            state:SetPhase("preparation","settings_changed")
            G.Flush()
        end
        G.Notice(ply,message or (ok and "Готово" or nil)); G.SendSnapshot(ply)
        return
    end
    if data.roundId~=state.roundId or not state:IsRunning() then return end
    hook.Run("RunQuestAction",ply,data)
end)
hook.Add("Think","RunQuest.Tick",function()
    local now=CurTime()
    if now<G.nextTick then return end
    G.nextTick=now+0.1
    state:Tick(now)
    if G.aiRespawn and now>=G.aiRespawn.at then
        if state:IsRunning() and G.aiRespawn.roundId==state.roundId then safe(RQ.Monsters,"Respawn",state.config) end
        G.aiRespawn=nil
    end
    if state:IsRunning() then
        RQ.Players.EnforceMovement()
        RQ.Players.TickRescue(now)
        local pos=RQ.Map and RQ.Map.GetPoint("evacuation")
        for _,ply in ipairs(player.GetHumans()) do
            local rec=G.GetPlayer(ply)
            local eligible=rec and rec.alive and ply:Alive() and ((rec.role=="runner" and state.phase=="extraction") or (rec.role=="special_forces" and state.phase=="withdrawal"))
            local id=G.PlayerId(ply)
            if eligible and pos and ply:GetPos():DistToSqr(pos)<=state.config.evacuation_radius^2 then
                G.evacuation[id]=G.evacuation[id] or now
                if now-G.evacuation[id]>=state.config.evacuation_duration then G.Escape(ply) end
            else G.evacuation[id]=nil end
        end
    end
    G.Flush()
    if now>=G.nextSnapshot then G.nextSnapshot=now+1; G.SendSnapshot() end
end)
hook.Add("ShutDown","RunQuest.Cleanup",G.Cleanup)
