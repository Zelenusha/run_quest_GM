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
