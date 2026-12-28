-- Server adapter regressions using small engine doubles, not a GMod simulation.
local base="gamemodes/run_quest/gamemode/"
local function load(path) return assert(loadstring(read_source(base..path)))() end
local checks=0
local function check(name,fn) fn(); checks=checks+1; print("PASS "..name) end
local hooks,commands,packets={}, {}, {}
hook={Add=function(event,name,fn) hooks[event]=hooks[event] or {}; hooks[event][name]=fn end,
    Remove=function(event,name) if hooks[event] then hooks[event][name]=nil end end,
    GetTable=function() return hooks end,Run=function() end}
concommand={Add=function(name,fn) commands[name]=fn end}
GM={}; GAMEMODE=GM; SERVER=true; MOVETYPE_WALK=2; MOVETYPE_NOCLIP=8; HUD_PRINTCONSOLE=2
local now=10
CurTime=function() return now end
game={GetMap=function() return "test_hills" end}
ErrorNoHalt=function() end
local vec={}; vec.__index=vec
function Vector(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0,_vector=true},vec) end
function vec:DistToSqr(other) return (self.x-other.x)^2+(self.y-other.y)^2+(self.z-other.z)^2 end
function vec.__add(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
function vec.__mul(a,b) return Vector(a.x*b,a.y*b,a.z*b) end
isvector=function(v) return type(v)=="table" and v._vector end
IsValid=function(v) return type(v)=="table" and v.valid==true end
local function entity(id,pos)
    local e={valid=true,id=id,pos=pos or Vector(),mode=MOVETYPE_WALK,nw={}}
    function e:IsPlayer() return self.isPlayer==true end
    function e:SteamID64() return self.id end
    function e:IsBot() return false end
    function e:Alive() return self.health>0 end
    function e:GetPos() return self.pos end
    function e:SetPos(v) self.pos=v end
    function e:GetForward() return Vector(1,0,0) end
    function e:GetMoveType() return self.mode end
    function e:SetMoveType(v) self.mode=v end
    function e:IsAdmin() return true end
    function e:HasWeapon() return true end
    function e:SetNW2Int(k,v) self.nw[k]=v end
    function e:SetNW2Float(k,v) self.nw[k]=v end
    function e:SetNW2Bool(k,v) self.nw[k]=v end
    function e:GetPhysicsObject() return {valid=true,EnableMotion=function() end,Wake=function() end} end
    function e:SetNoDraw(v) self.hidden=v end
    function e:SetSolid(v) self.solid=v end
    function e:Remove() self.valid=false end
    function e:DropObject() end
    return e
end
local ply=entity("1"); ply.isPlayer=true; ply.health=100
player={GetAll=function() return {ply} end,GetHumans=function() return {ply} end}
local message
net={Receive=function() end,Start=function(name) message={name=name} end,
    WriteTable=function(data) message.data=data end,
    Send=function() packets[#packets+1]=message; message=nil end,
    Broadcast=function() packets[#packets+1]=message; message=nil end}
util.AddNetworkString=function() end
RunQuest.Game=nil
RunQuest.Config={Get=function() return RunQuest.Schema.Defaults() end}
RunQuest.Players={transitioning={},Cleanup=function() end,Observe=function() end,Spawn=function() end}
RunQuest.Monsters={GetEntity=function() end}
local dropoff=Vector(1000,0,0)
RunQuest.Map={GetPoint=function(name) return name=="dropoff" and dropoff or Vector(500,0,0) end}
RunQuest.Objectives={GetSnapshot=function() return {} end}
RunQuest.Items={}
local rules=load("players/sh_rules.lua")
local radarMath=load("radar/sh_math.lua")
load("core/sv_game.lua")
local G=RunQuest.Game
local s=G.GetState(); s.phase="active"; s.roundId=1
local rec=s:AddPlayer("1","runner",true); rec.role="runner"; rec.alive=true; rec.hitsRemaining=2
G.startedId=1
check("world fall damage and cyclic owners are never treated as monster attacks",function()
    local world=entity("world")
    function world:IsWorld() return true end
    function world:GetOwner() error("world owner should not be queried") end
    assert(not G.IsMonsterEntity(world))
    local cycle=entity("cycle"); function cycle:GetOwner() return self end
    assert(not G.IsMonsterEntity(cycle))
    local damage={GetAttacker=function() return world end,GetInflictor=function() return world end,
        SetDamage=function() error("ordinary fall must not be a monster hit") end}
    hooks.EntityTakeDamage["RunQuest.MonsterDamage"](ply,damage)
    ply.health=95
    assert(rec.alive and rec.hitsRemaining==2 and s.phase=="active")
end)
check("round event failure releases the processing latch and retains diagnostics",function()
    hook.Run=function() error("controlled callback failure") end
    s:Emit("phase_changed"); G.Flush()
    assert(not G.flushing and G.lastError.where=="round_events")
    local calls=0; hook.Run=function() calls=calls+1 end
    s:Emit("phase_changed"); G.Flush(); assert(calls==1 and not G.flushing)
end)
local O
RunQuest.Objectives=nil
load("objectives/sv_objectives.lua"); O=RunQuest.Objectives
O.config=s.config; O.config.cargo_count=2; O.config.objective_generators=false; O.delivered=0
local cargo=entity("cargo",Vector()); cargo.RQId=1
local second=entity("cargo2",Vector()); second.RQId=2
O.cargo={cargo,second}
load("radar/sv_radar.lua")
check("radar arrows follow view yaw at a fixed radius including across north",function()
    local function expect(dx,dy,yaw,horizontal,vertical)
        local x,y=radarMath.ScreenDirection(radarMath.Bearing(dx,dy),yaw)
        assert(math.abs(x-horizontal)<1e-6 and math.abs(y-vertical)<1e-6)
    end
    expect(1,0,0,0,-1); expect(0,-100,0,1,0); expect(0,1,0,-1,0)
    expect(-1000,0,0,0,1); expect(1000,0,90,1,0); expect(1,0,90,1,0)
    expect(-1,0,-180,0,-1); expect(0,0,90,0,0)
end)
check("overlapping bearings count every target and preserve distinct nearby arrows",function()
    local pointers,center=radarMath.Pointers({
        {kind="cargo",bearing=-1},{kind="generator",bearing=1},{kind="generator",bearing=1},
        {kind="monster",bearing=6},{kind="cargo"},{kind="evacuation",bearing=180},
    })
    assert(center==1 and #pointers==3)
    local found={}
    for _,p in ipairs(pointers) do found[p.bearing%360]=p end
    assert(found[0].count==3 and table.concat(found[0].kinds,",")=="cargo,generator")
    assert(found[6].count==1 and found[6].halfWidth<found[180].halfWidth)
    assert(#radarMath.Pointers({})==0)
end)
check("direction packets cover all matching targets in range without positions or distances",function()
    local old=s.config
    s.config=RunQuest.Schema.Copy(old)
    s.config.radar_mode="direction"; s.config.radar_radius=100; s.config.radar_targets={"cargo"}
    cargo.pos,second.pos=Vector(100,0,0),Vector(20,0,0)
    hooks.Think["RunQuest.Radar"]()
    local packet=packets[#packets]
    assert(packet.name=="rq_radar" and packet.data.roundId==s.roundId and packet.data.mode=="direction")
    local targets=packet.data.targets
    assert(#targets==2 and targets[1].id~=targets[2].id)
    for _,target in ipairs(targets) do
        assert(target.bearing==0 and target.kind=="cargo" and not target.pos and not target.distance)
    end
    cargo.pos,second.pos=Vector(100,0,1),Vector(0,0,2)
    local vertical,status=RunQuest.Radar.GetTargets(ply)
    assert(status=="ok" and #vertical==1 and vertical[1].id=="cargo2" and vertical[1].bearing==nil)
    s.config.radar_targets={"evacuation"}
    local none,empty=RunQuest.Radar.GetTargets(ply)
    assert(#none==0 and empty=="empty")
    s.config=old; cargo.pos,second.pos=Vector(),Vector()
    assert(RunQuest.Radar.GetTargets(ply)[1].pos==cargo.pos)
end)
check("living runner can pick cargo and see radar after a nonlethal descent",function()
    local targets,status=RunQuest.Radar.GetTargets(ply)
    assert(#targets>=2 and status=="ok")
    O.UseCargo(cargo,ply)
    assert(cargo.RQCarrier==ply and O.GetSnapshot(ply).carried==1 and ply.nw.rq_carried==1)
    assert(#RunQuest.Radar.GetTargets(ply)>=2 and rec.alive)
end)
check("full inventory gives a notice instead of silently ignoring pickup",function()
    local before=#packets; O.UseCargo(second,ply)
    assert(second.RQCarrier==nil and O.GetSnapshot(ply).carried==1)
    assert(#packets==before+1 and packets[#packets].name=="rq_notice")
end)
check("deposit emits exactly one receipt and clears the inventory count",function()
    ply.pos=dropoff; now=now+1; O.Tick()
    assert(O.delivered==1 and O.GetSnapshot(ply).carried==0 and ply.nw.rq_carried==0)
    now=now+1; O.Tick(); assert(O.delivered==1)
    local receipts=0
    for _,packet in ipairs(packets) do if packet.name=="rq_cargo_feedback" and packet.data.kind=="delivered" then receipts=receipts+1 end end
    assert(receipts==1)
end)
check("late use and missing objectives cannot crash pickup or radar",function()
    local saved=O.config; O.config=nil
    O.UseCargo(second,ply); assert(second.RQCarrier==nil and #O.GetTargets()==0)
    local targets,status=RunQuest.Radar.GetTargets(ply)
    assert(#targets==0 and status=="objectives_unavailable")
    O.config=saved; s.phase="ended"; O.UseCargo(second,ply); assert(second.RQCarrier==nil)
    s.phase="active"
end)
check("objective Lua refresh preserves live cargo and configuration",function()
    local original=O; load("objectives/sv_objectives.lua")
    assert(RunQuest.Objectives==original and O.config==s.config and O.delivered==1 and O.cargo[2]==second)
end)
check("noclip is refused in every live phase including for admins",function()
    for _,phase in ipairs({"active","extraction","withdrawal"}) do
        assert(not rules.CanNoclip(phase,true,true) and not rules.CanNoclip(phase,false,true))
        assert(rules.CanNoclip(phase,true,false))
    end
    assert(rules.CanNoclip("preparation",true,true) and not rules.CanNoclip("preparation",false,true))
    load("players/sv_players.lua")
    ply.mode=MOVETYPE_NOCLIP; RunQuest.Players.EnforceMovement(); assert(ply.mode==MOVETYPE_WALK)
end)
load("items/sh_items.lua")
load("items/sv_items.lua")
local function equippedPlayer()
    local owner=entity("2")
    owner.isPlayer=true; owner.health=100
    function owner:StripWeapons() self.grants={} end
    function owner:StripAmmo() self.ammo=0 end
    function owner:GiveAmmo(amount) self.ammo=self.ammo+amount end
    function owner:HasWeapon(class) return self.grants[class]~=nil end
    function owner:Give(class)
        self.grants[class]=(self.grants[class] or 0)+1
        local weapon=entity(class)
        function weapon:GetPrimaryAmmoType() return class=="weapon_smg1" and 4 or -1 end
        return weapon
    end
    return owner
end
check("default fists accompany both role loadouts on spawn and respawn",function()
    local owner=equippedPlayer()
    local config=RunQuest.Schema.Defaults()
    list={Get=function(kind) return kind=="Weapon" and {weapon_fists={},weapon_smg1={}} or {} end}
    assert(RunQuest.Items.GiveLoadout(owner,"runner",config))
    assert(owner.grants.weapon_fists==1 and not owner.grants.weapon_rq_radar)
    config.radar_enabled=true
    for i=1,2 do
        assert(RunQuest.Items.GiveLoadout(owner,"special_forces",config))
        assert(owner.grants.weapon_smg1==1 and owner.ammo==90)
        assert(owner.grants.weapon_fists==1 and owner.grants.weapon_rq_radar==1)
    end
    for _,role in ipairs({"monster","observer"}) do
        local excluded=equippedPlayer()
        RunQuest.Items.GiveLoadout(excluded,role,config)
        assert(excluded.grants==nil)
    end
end)
check("old, explicit and opt-out loadouts keep custom grants without duplicate fists or radar",function()
    local owner=equippedPlayer()
    local config={runner_loadout={{class="weapon_smg1",ammo=7}},radar_enabled=true}
    local grant=RunQuest.Items.GiveLoadout
    assert(grant(owner,"runner",config) and owner.grants.weapon_fists==1 and owner.ammo==7)
    assert(#config.runner_loadout==1 and owner.grants.weapon_rq_radar==1)
    config.fists_enabled=false
    assert(grant(owner,"runner",config) and not owner.grants.weapon_fists and owner.grants.weapon_rq_radar==1)
    config.runner_loadout={{class="weapon_fists"},{class="weapon_rq_radar"}}
    assert(grant(owner,"runner",config) and owner.grants.weapon_fists==1)
    config.fists_enabled=true
    assert(grant(owner,"runner",config) and owner.grants.weapon_fists==1 and owner.grants.weapon_rq_radar==1)
end)
load("client/cl_spawnpicker.lua")
MOUSE_LEFT=1
local function panel(children)
    return {valid=true,GetChildren=function() return children or {} end}
end
check("native picker selects a model without invoking spawn or drag actions",function()
    local spawned,selected=0,nil
    local icon=panel(); icon.GetModelName=function() return "models/props/test.mdl" end
    icon.DoClick=function() spawned=spawned+1 end
    icon.OnMousePressed=icon.DoClick
    RunQuest.SpawnPicker.CaptureTree(panel({icon}),"model",function(value) selected=value end)
    icon:OnMousePressed(MOUSE_LEFT); icon:DoRightClick(); icon:DoMiddleClick()
    assert(selected=="models/props/test.mdl" and spawned==0)
end)
check("native weapon selection leaves the real Q menu untouched",function()
    local spawned,selected=0,nil
    local regular=panel(); regular.DoClick=function() spawned=spawned+1 end
    local icon=panel(); icon.GetSpawnName=function() return "weapon_smg1" end; icon.GetContentType=function() return "weapon" end
    icon.DoClick=regular.DoClick
    RunQuest.SpawnPicker.CaptureTree(panel({icon}),"weapon",function(value) selected=value end)
    icon:DoClick(); assert(selected=="weapon_smg1" and spawned==0)
    regular:DoClick(); assert(spawned==1)
end)
check("picker population preserves the real Q search hook even after a provider error",function()
    local updates=0
    local original=function() updates=updates+1 end
    hook.Add("PopulateWeapons","AddSearchContent_PopulateWeapons",original)
    local content={CallPopulateHook=function()
        for _,fn in pairs(hooks.PopulateWeapons) do fn() end
    end}
    assert(RunQuest.SpawnPicker.PopulateLocal(content,"PopulateWeapons"))
    assert(updates==0 and hooks.PopulateWeapons.AddSearchContent_PopulateWeapons==original)
    content.CallPopulateHook=function() error("provider failure") end
    assert(not RunQuest.SpawnPicker.PopulateLocal(content,"PopulateWeapons"))
    assert(hooks.PopulateWeapons.AddSearchContent_PopulateWeapons==original)
end)
check("retiring helicopter removes its model closure and all owned hooks",function()
    local removed=false
    hooks.ShutDown={['RunQuest.HelicopterCleanup']=function() removed=true end}
    hooks.Think=hooks.Think or {}; hooks.Think["RunQuest.HelicopterPosition"]=function() end
    load("client/cl_helicopter.lua")
    assert(removed and hooks.ShutDown["RunQuest.HelicopterCleanup"]==nil and hooks.Think["RunQuest.HelicopterPosition"]==nil)
end)
print("Runtime adapter regression groups: "..checks.." OK")
