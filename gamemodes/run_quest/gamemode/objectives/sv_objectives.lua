local RQ = RunQuest
local O = RQ.Objectives or {cargo={}, generators={}, sessions={}}
RQ.Objectives = O
local function participant(ply)
    local p=RQ.Game and RQ.Game.GetPlayer(ply)
    local state=RQ.Game and RQ.Game.GetState()
    return O.config~=nil and IsValid(ply) and state and RQ.PlayerRules.CanInteract(state.phase,p,ply:Alive(),ply:GetMoveType()==MOVETYPE_NOCLIP)
end
local function near(ply,ent) return IsValid(ent) and ply:GetPos():DistToSqr(ent:GetPos())<=150^2 end
local function carried(ply)
    local out={}
    for _,ent in ipairs(O.cargo) do if IsValid(ent) and ent.RQCarrier==ply and not ent.RQDelivered then out[#out+1]=ent end end
    return out
end
local function slowdown(ply)
    if IsValid(ply) then
        local count=#carried(ply)
        ply:SetNW2Int("rq_carried",count)
        ply:SetNW2Float("rq_carry_slowdown",count>0 and O.config and O.config.carry_slowdown or 0)
    end
end
local function feedback(ply,kind)
    if not IsValid(ply) then return end
    O.feedbackSerial=(O.feedbackSerial or 0)+1
    net.Start("rq_cargo_feedback")
    net.WriteTable({roundId=RQ.Game.GetState().roundId,sequence=O.feedbackSerial,kind=kind,
        carried=#carried(ply),delivered=O.delivered or 0,total=O.config and O.config.cargo_count or 0})
    net.Send(ply)
    RQ.Game.SendSnapshot(ply)
end
function O.DropCargo(ply)
    local count=#carried(ply)
    for _,ent in ipairs(carried(ply)) do
        ent.RQCarrier=nil
        ent:SetNoDraw(false); ent:SetSolid(SOLID_VPHYSICS)
        ent:SetPos(ply:GetPos()+ply:GetForward()*48+Vector(0,0,24))
        local phys=ent:GetPhysicsObject()
        if IsValid(phys) then phys:EnableMotion(true); phys:Wake() end
    end
    if IsValid(ply) then ply:DropObject() end
    slowdown(ply)
    if count>0 then feedback(ply,"dropped") end
end
function O.UseCargo(ent,ply)
    if not participant(ply) or not near(ply,ent) or ent.RQDelivered or IsValid(ent.RQCarrier) then return end
    if #carried(ply)>=O.config.carry_limit or (O.config.carry_mode=="hands" and #carried(ply)>0) then
        if (ply.RQNextCargoNotice or 0)<=CurTime() then
            ply.RQNextCargoNotice=CurTime()+1.5
            RQ.Game.Notice(ply,"Инвентарь заполнен. Сначала сдайте или сбросьте переносимый предмет.")
        end
        return
    end
    ent.RQCarrier=ply
    if O.config.carry_mode=="inventory" then
        ent:SetNoDraw(true); ent:SetSolid(SOLID_NONE)
        local phys=ent:GetPhysicsObject(); if IsValid(phys) then phys:EnableMotion(false) end
    else ply:PickupObject(ent); ent.RQPickTime=CurTime() end
    slowdown(ply)
    feedback(ply,"picked_up")
end
local function boardFor(ent)
    if not ent.RQBoard then ent.RQBoard=RQ.Puzzle.Generate(O.config.puzzle_size,O.config.puzzle_difficulty,
        RQ.Game.GetState().roundId*100003+ent.RQId*101+(ent.RQCompleted or 0)*13) end
    return ent.RQBoard
end
function O.UseGenerator(ent,ply)
    if not participant(ply) or not near(ply,ent) or ent.RQCompleted>=O.config.puzzle_levels then return end
    if ent.RQUser and IsValid(ent.RQUser) and ent.RQUser~=ply then return end
    local previous=O.sessions[ply]
    if previous and IsValid(previous.ent) then previous.ent.RQUser=nil; previous.ent:SetNW2Bool("rq_signalling",false) end
    O.sessionSerial=(O.sessionSerial or 0)+1
    local id=tostring(RQ.Game.GetState().roundId)..":"..O.sessionSerial
    O.sessions[ply]={id=id,ent=ent,level=ent.RQCompleted,expires=CurTime()+180}
    ent.RQUser=ply
    ent:SetNW2Bool("rq_signalling",true)
    local board=boardFor(ent)
    net.Start("rq_puzzle_open"); net.WriteTable({sessionId=id,roundId=RQ.Game.GetState().roundId,objectiveId=ent.RQId,
        size=board.size,pairs=board.pairs,completedLevels=ent.RQCompleted,totalLevels=O.config.puzzle_levels}); net.Send(ply)
end
local function close(ply)
    local session=O.sessions[ply]
    if session and IsValid(session.ent) and session.ent.RQUser==ply then session.ent.RQUser=nil; session.ent:SetNW2Bool("rq_signalling",false) end
    O.sessions[ply]=nil
end
hook.Add("RunQuestAction","RunQuest.ObjectiveAction",function(ply,data)
    if data.action=="drop_cargo" then O.DropCargo(ply); return end
    if data.action~="puzzle_submit" and data.action~="puzzle_close" then return end
    local session=O.sessions[ply]
    if not session or session.id~=data.sessionId then return end
    if data.action=="puzzle_close" then close(ply); return end
    local ent=session.ent
    if not participant(ply) or not near(ply,ent) or session.expires<CurTime() or ent.RQCompleted~=session.level then close(ply); return end
    local ok,reason=RQ.Puzzle.Validate(boardFor(ent),data.paths)
    if ok then
        ent.RQCompleted=ent.RQCompleted+1
        ent:SetNW2Int("rq_levels",ent.RQCompleted)
        ent.RQBoard=nil
        close(ply)
    end
    net.Start("rq_puzzle_result"); net.WriteTable({ok=ok,reason=reason,completedLevels=ent.RQCompleted,totalLevels=O.config.puzzle_levels}); net.Send(ply)
    O.CheckComplete()
end)
function O.CheckComplete()
    if not O.config or not RQ.Game.GetState():IsRunning() then return end
    local values={}
    if O.config.objective_cargo then values[#values+1]=(O.delivered or 0)>=O.config.cargo_count end
    if O.config.objective_generators then
        local completed=0
        for _,ent in ipairs(O.generators) do if IsValid(ent) and ent.RQCompleted>=O.config.puzzle_levels then completed=completed+1 end end
        values[#values+1]=completed>=O.config.generator_count
    end
    local complete=O.config.objective_combine=="all"
    for _,value in ipairs(values) do
        if O.config.objective_combine=="all" then complete=complete and value else complete=complete or value end
    end
    if #values==0 then complete=true end
    if complete then RQ.Game.ObjectivesComplete() end
end
function O.Start(config)
    O.Cleanup()
    O.config=config; O.delivered=0
    local layout=RQ.Map.GetLayout()
    local function spawn(class,entries,count,out)
        for i=1,count do
            local ent=ents.Create(class)
            if not IsValid(ent) or not entries[i] then return false,"Не удалось создать "..class end
            ent.RQId=i; ent.RQCompleted=0
            ent:SetPos(RQ.Map.ToVector(entries[i].pos)+Vector(0,0,12))
            if class=="rq_cargo" then ent.RQModel=config.cargo_model end
            ent:Spawn(); out[#out+1]=ent
        end
        return true
    end
    if config.objective_cargo then
        if not util.IsValidModel(config.cargo_model) then return false,"Модель предмета недоступна: "..config.cargo_model end
        local ok,err=spawn("rq_cargo",layout.cargo,config.cargo_count,O.cargo); if not ok then return ok,err end
    end
    if config.objective_generators then
        local ok,err=spawn("rq_generator",layout.generators,config.generator_count,O.generators); if not ok then return ok,err end
    end
    O.CheckComplete()
    return true
end
function O.Cleanup()
    for _,ply in ipairs(player.GetAll()) do ply:SetNW2Float("rq_carry_slowdown",0); ply:SetNW2Int("rq_carried",0) end
    for _,group in ipairs({O.cargo,O.generators}) do for _,ent in ipairs(group) do if IsValid(ent) then ent:Remove() end end end
    O.cargo,O.generators,O.sessions,O.config={}, {}, {}, nil
end
function O.GetSnapshot(ply)
    local config=O.config or (RQ.Game and RQ.Game.GetState().config) or {}
    local complete=0
    for _,ent in ipairs(O.generators) do if IsValid(ent) and O.config and ent.RQCompleted>=O.config.puzzle_levels then complete=complete+1 end end
    return {delivered=O.delivered or 0,cargoTotal=config.cargo_count or 0,generatorsDone=complete,
        generatorTotal=config.generator_count or 0,carried=IsValid(ply) and #carried(ply) or 0,
        ready=O.config~=nil,carryLimit=config.carry_limit or 0}
end
function O.GetTargets()
    local out={}
    if not O.config then return out end
    for _,ent in ipairs(O.cargo) do
        if IsValid(ent) and not ent.RQDelivered then out[#out+1]={id="cargo"..ent.RQId,kind="cargo",pos=IsValid(ent.RQCarrier) and ent.RQCarrier:GetPos() or ent:GetPos(),entity=ent} end
    end
    for _,ent in ipairs(O.generators) do
        if IsValid(ent) then out[#out+1]={id="generator"..ent.RQId,kind="generator",pos=ent:GetPos(),entity=ent,completed=ent.RQCompleted>=O.config.puzzle_levels,signalling=IsValid(ent.RQUser)} end
    end
    return out
end
function O.Tick()
    if not O.config or not RQ.Game.GetState():IsRunning() then return end
    if (O.nextTick or 0)>CurTime() then return end
    O.nextTick=CurTime()+0.2
    for ply,session in pairs(O.sessions) do
        if not participant(ply) or not near(ply,session.ent) or session.expires<CurTime() then close(ply) end
    end
    local dropoff=RQ.Map.GetPoint("dropoff")
    for _,ent in ipairs(O.cargo) do
        if IsValid(ent) and ent.RQCarrier and not IsValid(ent.RQCarrier) then
            ent.RQCarrier=nil; ent:SetNoDraw(false); ent:SetSolid(SOLID_VPHYSICS)
            local phys=ent:GetPhysicsObject(); if IsValid(phys) then phys:EnableMotion(true); phys:Wake() end
        end
        if IsValid(ent) and IsValid(ent.RQCarrier) then
            local ply=ent.RQCarrier
            if not participant(ply) then O.DropCargo(ply)
            elseif dropoff and ply:GetPos():DistToSqr(dropoff)<=96^2 then
                ent.RQDelivered=true; ent.RQCarrier=nil; ent:Remove(); O.delivered=O.delivered+1; slowdown(ply)
                feedback(ply,"delivered"); O.CheckComplete()
                if not O.config then return end
            elseif O.config.carry_mode=="hands" and CurTime()>(ent.RQPickTime or 0)+0.4 and not ent:IsPlayerHolding() then
                ent.RQCarrier=nil; slowdown(ply); feedback(ply,"dropped")
            end
        end
    end
    for _,ent in ipairs(O.generators) do
        if IsValid(ent) and IsValid(ent.RQUser) and (O.config.generator_signal=="sound" or O.config.generator_signal=="both") and
            (ent.RQNextSound or 0)<CurTime() then
            ent.RQNextSound=CurTime()+2
            ent:EmitSound("ambient/machines/machine3.wav",75,95,0.65)
        end
    end
end
hook.Add("Think","RunQuest.ObjectivesTick",function()
    if RQ.Game and RQ.Game.Try then RQ.Game.Try("objectives_tick",O.Tick) end
end)
