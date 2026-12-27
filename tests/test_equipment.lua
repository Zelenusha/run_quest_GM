local base="gamemodes/run_quest/gamemode/"
local function load(path) return assert(loadstring(read_source(base..path)))() end
load("items/sh_items.lua")
local E=load("items/sh_loadout_editor.lua")
local S=RunQuest.Schema
local function check(name,fn) fn(); print("PASS "..name) end
local catalog={weapons={{class="weapon_light",name="ФОНАРИК",category="Horror Items"},
    {class="weapon_smg1",name="SMG",category="Half-Life 2"},
    {class="weapon_rq_radar",name="Радар",category="Run Quest"}},
    entities={{class="item_battery",name="Батарейка",category="Horror Items"}}}
check("equipment search supports Russian names, categories and literal punctuation",function()
    local editor=E.new(S.Defaults()); editor:SetCatalog(catalog)
    assert(#editor:GetChoices("runner_loadout","фонарик")==1)
    assert(#editor:GetChoices("world_items","horror")==2)
    assert(#editor:GetChoices("world_items","","Horror Items")==2)
    assert(#editor:GetChoices("world_items","%") == 0)
end)
check("equipment roles stay independent and reject duplicate and non-weapon grants",function()
    local settings=S.Defaults(); local editor=E.new(settings); editor:SetCatalog(catalog)
    assert(editor:Add("runner_loadout","weapon_light"))
    assert(not editor:Add("runner_loadout","weapon_light"))
    assert(not editor:Add("runner_loadout","item_battery"))
    assert(editor:Add("world_items","item_battery"))
    assert(#settings.runner_loadout==0 and #editor:GetValue("sf_loadout")==1)
    assert(editor:Add("runner_loadout","weapon_rq_radar"))
end)
check("equipment numbers are typed and survive catalog refresh",function()
    local editor=E.new(S.Defaults()); editor:SetCatalog(catalog)
    assert(editor:Add("world_items","item_battery"))
    assert(editor:SetNumber("world_items",1,"count",7))
    assert(editor:SetNumber("world_items",1,"respawn",12.5))
    assert(not editor:SetNumber("world_items",1,"count",0))
    assert(not editor:SetNumber("world_items",1,"count",2.5))
    assert(not editor:SetNumber("sf_loadout",1,"ammo",-1))
    assert(editor:SetNumber("sf_loadout",1,"ammo",120))
    editor:SetCatalog({weapons={},entities={}})
    assert(editor:GetValue("world_items")[1].count==7)
    assert(editor:GetValue("sf_loadout")[1].ammo==120)
    local draft=S.Defaults(); for k,v in pairs(editor:Export()) do draft[k]=v end
    assert(S.Validate(draft))
    assert(editor:Remove("world_items",1) and #editor:GetValue("world_items")==0)
end)
check("legacy presets and missing-addon items survive editor round-trip",function()
    local settings=S.Defaults(); settings.runner_loadout={{class="weapon_missing",ammo=55}}
    local editor=E.new(settings); editor:SetCatalog(catalog)
    local exported=editor:GetValue("runner_loadout"); exported[1].ammo=999
    assert(editor:GetValue("runner_loadout")[1].ammo==55)
    assert(editor:Remove("runner_loadout",1))
    assert(settings.runner_loadout[1].class=="weapon_missing")
end)

IN_JUMP,IN_DUCK,IN_FORWARD,MOVETYPE_WALK=2,4,8,2
local callbacks={}
hook={Add=function(_,name,fn) callbacks[name]=fn end}
bit={band=function(a,b)
    local out,p=0,1
    for i=1,32 do if a%2==1 and b%2==1 then out=out+p end; a=math.floor(a/2); b=math.floor(b/2); p=p*2 end
    return out
end,bnot=function(a) return 4294967295-a end}
local movement=load("players/sh_movement.lua")
math.Clamp=function(value,min,max) return math.max(min,math.min(max,value)) end
Vector=function(x,y,z) return {x=x or 0,y=y or 0,z=z or 0} end
FrameTime=function() return 1/66 end
MASK_PLAYERSOLID=1
local blocked=false
util={TraceHull=function() return {Hit=blocked} end}
local function fixtures()
    local p={enabled=true,alive=true,grounded=true,vehicle=false,water=0,mode=MOVETYPE_WALK,slowdown=0}
    function p:GetNW2Bool() return self.enabled end
    function p:Alive() return self.alive end
    function p:InVehicle() return self.vehicle end
    function p:GetMoveType() return self.mode end
    function p:WaterLevel() return self.water end
    function p:IsOnGround() return self.grounded end
    function p:GetNW2Float() return self.slowdown end
    function p:GetRunSpeed() return 300 end
    function p:GetHull() return Vector(-16,-16,0),Vector(16,16,72) end
    local m={buttons=14,old=8,velocity=Vector(500,0,0)}
    function m:KeyDown(k) return bit.band(self.buttons,k)~=0 end
    function m:KeyPressed(k) return self:KeyDown(k) and bit.band(self.old,k)==0 end
    function m:GetButtons() return self.buttons end
    function m:SetButtons(v) self.buttons=v end
    function m:GetOldButtons() return self.old end
    function m:SetOldButtons(v) self.old=v end
    function m:GetVelocity() return self.velocity end
    function m:SetVelocity(v) self.velocity=v end
    function m:GetOrigin() return Vector() end
    return p,m
end
local function simulateJump(p,m)
    movement.SetupBhop(p,m)
    p.grounded=false; m.velocity=Vector(250,0,200)
    movement.OnJump(p); movement.FinishBhop(p,m)
end
check("manual bhop preserves existing speed only after a real fresh jump",function()
    local p,m=fixtures(); simulateJump(p,m)
    assert(m.velocity.x==500 and m.velocity.z==200 and m.buttons==14 and m.old==8)
    p,m=fixtures(); movement.SetupBhop(p,m); m.velocity=Vector(250,0,0); movement.FinishBhop(p,m)
    assert(m.velocity.x==250)
end)
check("holding jump or pressing before landing does not auto bhop",function()
    local p,m=fixtures(); m.old=10; simulateJump(p,m); assert(m.velocity.x==250 and m.old==10)
    p,m=fixtures(); p.grounded=false; simulateJump(p,m); assert(m.velocity.x==250)
end)
check("bhop respects collisions, water, ladders, vehicles and disabled players",function()
    for _,change in ipairs({{enabled=false},{alive=false},{water=2},{mode=9},{vehicle=true}}) do
        local p,m=fixtures(); for k,v in pairs(change) do p[k]=v end
        simulateJump(p,m); assert(m.velocity.x==250)
    end
    local p,m=fixtures(); blocked=true; simulateJump(p,m); assert(m.velocity.x==250); blocked=false
end)
check("manual bhop does not bypass cargo slowdown",function()
    load("objectives/sh_movement.lua")
    for _,bhopFirst in ipairs({true,false}) do
        local p,m=fixtures(); p.slowdown=0.3; m.maxSpeed=300; m.maxClientSpeed=300
        function m:GetMaxSpeed() return self.maxSpeed end
        function m:GetMaxClientSpeed() return self.maxClientSpeed end
        function m:SetMaxSpeed(v) self.maxSpeed=v end
        function m:SetMaxClientSpeed(v) self.maxClientSpeed=v end
        if bhopFirst then movement.SetupBhop(p,m) end
        callbacks.RunQuestCargoMovement(p,m)
        if not bhopFirst then movement.SetupBhop(p,m) end
        p.grounded=false; m.velocity=Vector(150,0,200)
        movement.OnJump(p); movement.FinishBhop(p,m)
        assert(m.maxSpeed==210 and m.maxClientSpeed==210 and m.velocity.x==210 and m.buttons==14)
    end
end)
