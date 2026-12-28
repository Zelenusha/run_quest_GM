-- Opt-in local test addon. Never packaged with the gamemode or Workshop release.
-- Uses one human host and a simulated participant; does not prove two-client networking.
if engine.ActiveGamemode()~="run_quest" then return end
util.AddNetworkString("rq_test_ack")
net.Receive("rq_test_ack",function(_,ply)
    if not ply:IsAdmin() then return end
    local w,e,m=net.ReadUInt(16),net.ReadUInt(16),net.ReadUInt(16)
    file.CreateDir("run_quest")
    file.Write("run_quest/smoke_client.txt","PASS catalog received: weapons="..w.." entities="..e.." models="..m)
    print("[RQ TEST CLIENT] PASS catalog received weapons="..w.." entities="..e.." models="..m)
end)
local log={}
local host,bot,original,layout,randomIndex,originalSettings
local function record(text) log[#log+1]=text; print("[RQ TEST] "..text) end
local function check(condition,message) assert(condition,message); record("PASS "..message) end
local function finish(error)
    local RQ=RunQuest
    if originalSettings then RQ.Config.Apply(originalSettings) end
    RQ.Game.Cleanup()
    local s=RQ.Game.GetState()
    s.phase="preparation"; s.enabled=false; s.deadline=nil; s.events={}; s.randomIndex=randomIndex
    if original then s.config=original end
    if layout then RQ.Map.layout=layout end
    if IsValid(bot) then bot:Kick("Run Quest smoke complete") end
    if IsValid(host) then
        local p=RQ.Game.GetPlayer(host)
        if p then p.role="observer"; p.alive=false; p.ready=false end
        RQ.Players.Observe(host)
        host:ConCommand("rq_settings")
    end
    if error then record("FAIL "..tostring(error)) else record("COMPLETE") end
    file.CreateDir("run_quest")
    file.Write("run_quest/smoke_result.txt",table.concat(log,"\n"))
    RQ.Game.SendSnapshot()
end
local function persistenceAndLighting(RQ)
    local originalSettings=assert(RQ.Config.Get())
    local changed=table.Copy(originalSettings); changed.monster_health=3171
    changed.monster_control="ai"; changed.monster_provider="npc:npc_zombie"
    changed.radar_mode="direction"; changed.fists_enabled=false
    local name="rq_smoke_"..math.floor(SysTime()*100)
    check(RQ.Config.Apply(changed),"typed configuration apply")
    check(RQ.Config.SavePreset(name),"preset JSON save and read-back")
    changed.monster_health=7311; changed.radar_mode="position"; changed.fists_enabled=true
    changed.monster_control="player"; changed.monster_provider="pill:zombie"
    RQ.Config.Apply(changed)
    check(RQ.Config.LoadPreset(name),"preset load")
    check(RQ.Config.Get().monster_health==3171,"preset restores selected health")
    local restored=RQ.Config.Get()
    check(restored.monster_provider=="npc:npc_zombie" and restored.monster_control=="ai","preset restores selected NPC and AI mode")
    changed.monster_provider="pill:rq_missing_form"
    check(not RQ.Config.Apply(changed) and RQ.Config.Get().monster_provider=="npc:npc_zombie","unregistered monster rejected without changing selection")
    check(restored.radar_mode=="direction" and restored.fists_enabled==false,"preset restores directional radar and disabled automatic fists")
    RQ.Config.Apply(originalSettings)
    file.Delete("run_quest/presets/"..name..".json")
    check(not RQ.Config.LoadPreset("../bad"),"preset path traversal rejected")
    local savedLayout=table.Copy(RQ.Map.GetLayout())
    concommand.GetTable().rq_layout_save(host,"rq_layout_save",{name})
    RQ.Map.layout=nil
    concommand.GetTable().rq_layout_load(host,"rq_layout_load",{name})
    check(RQ.Map.GetPoint("evacuation") and #RQ.Map.GetLayout().cargo==#savedLayout.cargo,"manual layout JSON round-trip")
    file.Delete("run_quest/layouts/"..game.GetMap().."/"..name..".json")
    check(RQ.Environment.Apply("night"),"real map lighting profile applies")
    RQ.Environment.Restore()
    check(RQ.Environment.baseline==nil,"lighting restores baseline")
end
local function step(delay,fn)
    timer.Simple(delay,function()
        local ok,err=xpcall(fn,debug.traceback)
        if not ok then finish(err) end
    end)
end
local function checkRadarSwitch(RQ,s,onReady)
    check(host:HasWeapon("weapon_fists") and host:HasWeapon("weapon_rq_radar"),"runner has fists alongside the radar")
    local oldRadius,oldTargets=s.config.radar_radius,s.config.radar_targets
    s.config.radar_mode="direction"; s.config.radar_radius=50000; s.config.radar_targets={"cargo","generator"}
    local targets,status=RQ.Radar.GetTargets(host)
    local kinds={}
    for _,target in ipairs(targets) do
        assert(target.pos==nil and target.distance==nil and type(target.bearing)=="number")
        kinds[target.kind]=true
    end
    check(status=="ok" and #targets==2 and kinds.cargo and kinds.generator,"direction radar sends both selected bearings without positions")
    RQ.Game.SendSnapshot(host)
    host:SelectWeapon("weapon_rq_radar")
    step(1.5,function()
        check(host:GetActiveWeapon()==host:GetWeapon("weapon_rq_radar"),"runner switches to radar")
        host:SelectWeapon("weapon_fists")
        step(0.7,function()
            check(host:GetActiveWeapon()==host:GetWeapon("weapon_fists"),"runner can holster radar and select fists")
            s.config.radar_mode="position"; s.config.radar_radius=oldRadius; s.config.radar_targets=oldTargets
            onReady()
        end)
    end)
end
local function checkMoreMonsters(RQ,s,onReady)
    step(4,function()
        local ai=RQ.Monsters.GetEntity()
        check(IsValid(ai) and RQ.Monsters.GetStatus().ready and ai:Health()==3210,"NextBot initialization then HP override")
        RQ.Game.Cleanup()
        local c=table.Copy(s.config)
        c.monster_control="player"; c.monster_provider="pill:zombie"
        local ok,err=RQ.Monsters.Start(c,host)
        check(ok,"selected Zombie Pill starts "..tostring(err))
        step(0.8,function()
            local status=RQ.Monsters.GetStatus()
            local costume=pk_pills.getMappedEnt(host)
            check(status.ready and status.provider==c.monster_provider and status.primaryAttack=="addon"
                and host:Health()==3210 and IsValid(costume) and costume:GetPillForm()=="zombie","selected Pill applied with addon attack and configured HP")
            RQ.Game.Cleanup()
            c.monster_control="ai"; c.monster_provider="npc:npc_zombie"
            local started,reason=RQ.Monsters.Start(c)
            check(started,"selected Zombie NPC starts "..tostring(reason))
            step(0.5,function()
                local npc=RQ.Monsters.GetEntity()
                check(IsValid(npc) and npc:GetClass()=="npc_zombie" and RQ.Monsters.GetStatus().ready and npc:Health()==3210,"selected NPC class and HP applied")
                RQ.Game.Cleanup()
                -- Entity:Remove finishes after this tick.
                step(0.1,function()
                    check(not IsValid(npc) and not IsValid(pk_pills.getMappedEnt(host)),"selected monsters cleaned up")
                    onReady()
                end)
            end)
        end)
    end)
end
local function checkRunnerNight(RQ,s)
    local c=RQ.Schema.Defaults()
    c.placement_mode="auto"; c.monster_control="ai"; c.monster_provider="npc:npc_zombie"
    c.lighting="night"
    check(RQ.Game.Enable(host,c),"second round accepts selected NPC and night")
    GAMEMODE:ShowSpare2(host)
    GAMEMODE:ShowSpare2(bot)
    step(6,function()
        local status=RQ.Monsters.GetStatus()
        check(s.phase=="active" and status.ready and status.provider==c.monster_provider
            and RQ.Game.GetPlayer(host).role=="runner" and RQ.Environment.mode=="night","F4 runner round uses chosen AI and night")
        s:Finish("admin_stopped",false); RQ.Game.Flush(); RQ.Game.SendSnapshot()
        step(1.5,function()
            check(RQ.Environment.mode=="day" and not RQ.Environment.baseline and not RQ.Monsters.GetEntity(),"day and empty monster slot restored after round")
            finish()
        end)
    end)
end
local function start()
    local RQ=RunQuest
    host=player.GetHumans()[1]
    if not IsValid(host) then timer.Simple(1,start); return end
    local s=RQ.Game.GetState()
    if #player.GetHumans()~=1 or #player.GetBots()>0 or s:IsRunning() then
        record("SKIP: smoke requires one human, no bots, and no active round")
        return
    end
    originalSettings=assert(RQ.Config.Get())
    original=table.Copy(s.config); layout=table.Copy(RQ.Map.GetLayout()); randomIndex=s.randomIndex
    check(engine.ActiveGamemode()=="run_quest","gamemode loaded")
    local providers=RQ.Monsters.GetProviders()
    check(providers[1].capabilities.player and providers[1].capabilities.ai,"Adam Pill and NextBot registered")
    local c=RQ.Schema.Defaults()
    c.placement_mode="auto"; c.cargo_count=1; c.generator_count=1; c.puzzle_levels=2
    c.monster_health=3210; c.radar_enabled=true; c.runner_hits=2; c.death_mode="special_forces"
    c.lighting="night"
    s.config=c
    check(RQ.Map.PrepareRound(c),"automatic reachable layout")
    local valid,reason=RQ.Map.Validate(c); check(valid,"layout validation "..tostring(reason))
    bot=player.CreateNextBot("RQ test participant")
    check(IsValid(bot),"simulated participant spawned")
    step(1,function()
        local bp=RQ.Game.GetPlayer(bot)
        check(bp~=nil,"bot record created")
        bp.human=true -- Test-only simulation, never changes product minimum-player checks.
        s.randomIndex=function() return 1 end
        check(RQ.Game.Enable(host,c),"night settings enabled via host draft")
        local hp=RQ.Game.GetPlayer(host)
        GAMEMODE:ShowSpare2(host); check(s.phase=="waiting","one ready cannot start")
        GAMEMODE:ShowSpare2(bot)
        check(s.phase=="active","all simulated participants ready starts immediately")
        check(RQ.Environment.mode=="night" and RQ.Environment.baseline and RQ.Game.GetSnapshot(host).config.lighting=="night","F4 applies construct night profile and broadcasts night setting")
        step(3,function()
            local status=RQ.Monsters.GetStatus()
            check(status.ready and host:Health()==3210,"Pill initialization then HP override")
            check(#ents.FindByClass("rq_cargo")==1 and #ents.FindByClass("rq_generator")==1,"objective entities spawned")
            check(RQ.Game.GetPlayer(bot).role=="runner" and bot:Alive(),"runner role applied to entity")
            bot:SetPos(host:GetPos()+host:GetForward()*70)
            host:SetEyeAngles((bot:WorldSpaceCenter()-host:EyePos()):Angle())
            local costume=pk_pills.getMappedEnt(host)
            costume.formTable.attack.func(host,costume)
            check(RQ.Game.GetPlayer(bot).hitsRemaining==1 and bot:Alive(),"actual Pill primary attack consumes one hit")
            bot:SetPos(RQ.Map.GetPoint("runner_spawn"))
            RQ.Monsters.SetInvulnerable(true)
            host:TakeDamage(10,bot,bot)
            check(host:Health()==3210,"explicit monster invulnerability")
            RQ.Monsters.SetInvulnerable(false)
            host:TakeDamage(10,bot,bot)
            check(host:Health()==3200,"monster receives configured weapon damage")
            -- Restore hit counter for objective tests.
            RQ.Game.GetPlayer(bot).hitsRemaining=2
            RQ.Game.Cleanup()
            record("cleanup model="..host:GetModel().." mapped="..tostring(pk_pills.getMappedEnt(host)).." EAEnt="..tostring(EAEnt and EAEnt(host)))
            s.config.monster_control="ai"
            local ok,err=RQ.Monsters.Start(s.config)
            check(ok,"AI spawn "..tostring(err))
            checkMoreMonsters(RQ,s,function()
                -- Human becomes a runner for real Use / carry / minigame / rescue checks.
                hp.role="runner"; hp.alive=true; hp.hitsRemaining=2
                bp.role="observer"; bp.alive=false
                s.monsterId=nil; s.phase="active"; s.config.objective_combine="all"
                RQ.Players.Spawn(host,hp)
                check(RQ.Objectives.Start(s.config),"objectives restarted")
                checkRadarSwitch(RQ,s,function()
                    local fall=DamageInfo(); fall:SetDamage(2); fall:SetDamageType(DMG_FALL)
                    fall:SetAttacker(game.GetWorld()); fall:SetInflictor(game.GetWorld())
                    host:TakeDamageInfo(fall)
                    check(host:Alive() and hp.alive and hp.role=="runner" and s.phase=="active","nonlethal fall keeps runner and round active")
                    check(GAMEMODE:PlayerNoClip(host,true)==false,"noclip command refused in active round")
                    host:SetMoveType(MOVETYPE_NOCLIP); RQ.Players.EnforceMovement()
                    check(host:GetMoveType()==MOVETYPE_WALK,"forced runner noclip corrected")
                    local cargo=ents.FindByClass("rq_cargo")[1]
                    host:SetPos(cargo:GetPos()+Vector(0,0,8))
                    RQ.Objectives.UseCargo(cargo,host)
                    check(RQ.Objectives.GetSnapshot(host).carried==1,"cargo pickup and inventory")
                    check(#RQ.Radar.GetTargets(host)>0,"radar targets remain available after fall and pickup")
                    host:SetPos(RQ.Map.GetPoint("dropoff"))
                    step(0.5,function()
                        check(RQ.Objectives.GetSnapshot(host).delivered==1,"cargo dropoff increments once")
                        local gen=ents.FindByClass("rq_generator")[1]
                        host:SetPos(gen:GetPos()+Vector(0,0,8))
                        RQ.Objectives.UseGenerator(gen,host)
                        local session=RQ.Objectives.sessions[host]
                        check(session~=nil,"generator Use opens server session")
                        hook.Run("RunQuestAction",host,{action="puzzle_submit",sessionId=session.id,paths={},roundId=s.roundId})
                        check(gen.RQCompleted==0,"invalid puzzle does not grant progress")
                        local _,solution=RQ.Puzzle.Generate(s.config.puzzle_size,s.config.puzzle_difficulty,s.roundId*100003+gen.RQId*101)
                        hook.Run("RunQuestAction",host,{action="puzzle_submit",sessionId=session.id,paths=solution,roundId=s.roundId})
                        check(gen.RQCompleted==1 and s.phase=="active","first generator level persists")
                        bp.role="runner"; bp.alive=true; RQ.Players.Spawn(bot,bp)
                        bot:SetPos(gen:GetPos()+Vector(0,0,8))
                        RQ.Objectives.UseGenerator(gen,bot)
                        local second=RQ.Objectives.sessions[bot]
                        check(second and second.level==1,"another participant continues shared progress")
                        local _,nextSolution=RQ.Puzzle.Generate(s.config.puzzle_size,s.config.puzzle_difficulty,s.roundId*100003+gen.RQId*101+13)
                        hook.Run("RunQuestAction",bot,{action="puzzle_submit",sessionId=second.id,paths=nextSolution,roundId=s.roundId})
                        bp.role="observer"; bp.alive=false; RQ.Players.Observe(bot)
                        check(gen.RQCompleted==2 and s.phase=="extraction","server validates final puzzle and opens evacuation")
                        local oldDuration=s.config.evacuation_duration
                        s.config.evacuation_duration=1
                        host:SetPos(RQ.Map.GetPoint("evacuation"))
                        step(0.4,function()
                            local before=RQ.Game.evacuation[hp.id]
                            check(before~=nil,"evacuation dwell starts inside zone")
                            host:SetPos(RQ.Map.GetPoint("evacuation")+Vector(1000,0,0))
                            step(0.3,function()
                                check(RQ.Game.evacuation[hp.id]==nil,"leaving evacuation resets dwell")
                                host:SetPos(RQ.Map.GetPoint("evacuation"))
                                step(1.4,function()
                                    check(hp.runnerEscaped and hp.result=="win" and hp.role=="special_forces","runner escape commits win then becomes SF")
                                    check(host:HasWeapon("weapon_fists") and host:HasWeapon("weapon_smg1") and host:HasWeapon("weapon_rq_radar"),"SF receives fists alongside configured weapon and radar")
                                    check(s.phase=="withdrawal","all runners resolved starts SF withdrawal")
                                    host:SetPos(RQ.Map.GetPoint("evacuation"))
                                    step(1.4,function()
                                        check(s.phase=="ended" and hp.result=="win","last SF evacuation ends round")
                                        s.config.evacuation_duration=oldDuration
                                        persistenceAndLighting(RQ)
                                        checkRunnerNight(RQ,s)
                                    end)
                                end)
                            end)
                        end)
                    end)
                end)
            end)
        end)
    end)
end
hook.Add("InitPostEntity","RQ.IntegrationSmoke",function() timer.Simple(5,function()
    local ok,err=xpcall(start,debug.traceback)
    if not ok then finish(err) end
end) end)
concommand.Add("rq_test_run",function(ply)
    if IsValid(ply) and not ply:IsAdmin() then return end
    local ok,err=xpcall(start,debug.traceback)
    if not ok then finish(err) end
end)
