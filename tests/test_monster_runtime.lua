-- Isolate the GLua test doubles from other suites using the same interpreter.
local source = read_source("gamemodes/run_quest/gamemode/monsters/sv_monsters.lua")
local hooks, scheduled, registered, deaths = {}, {}, {}, 0
local function check(name, run)
    run()
    print("PASS " .. name)
end
local function drain()
    local batch = scheduled
    scheduled = {}
    for _, fn in ipairs(batch) do fn() end
end
local function nativeAttack() return "addon" end
local function mockEntity(class)
    local e = {valid=true, class=class, max=100, hp=100, model="original", keys={}, KillTarget=nativeAttack}
    function e:GetMaxHealth() return self.max end
    function e:SetMaxHealth(v) self.max=v end
    function e:Health() return self.hp end
    function e:SetHealth(v) self.hp=v end
    function e:GetModel() return self.model end
    function e:SetModel(v) self.model=v end
    function e:Freeze(v) self.frozen=v end
    function e:IsFrozen() return self.frozen or false end
    function e:SetPos(v) self.pos=v end
    function e:SetSkin(v) self.skin=v end
    function e:SetKeyValue(k,v) self.keys[k]=v end
    function e:SetCreator(p) self.owner=p end
    function e:AddRelationship(v) self.relationship=v end
    function e:Remove() self.valid=false; hooks["RunQuest.MonsterRemoved"](self) end
    function e:IsNPC() return self.class=="npc_zombie" end
    function e:IsPlayer() return self.class=="player" end
    function e:Alive() return self.hp>0 end
    function e:Spawn() self.hp=10 end
    function e:Activate() end
    function e:GodEnable() self.god=true end
    function e:GodDisable() self.god=false end
    function e:HasGodMode() return self.god end
    return e
end
local host, sf = mockEntity("player"), mockEntity("player")
local form = {attack={func=nativeAttack}}
local pills = {getMappedEnt=function(p) return p.pill end, unmapEnt=function(p) p.pill=nil end}
function pills.apply(p,name)
    local c = mockEntity("costume")
    c.formTable=form
    function c:GetPillForm() return name end
    function c:GetPillUser() return p end
    function c:GetPuppet() return self.puppet end
    c.puppet=mockEntity("puppet")
    p.pill=c
    p.hp=200
    return c
end
local providers = {
    ["pill:demo"]={id="pill:demo", name="demo", pill="demo"},
    ["npc:test"]={id="npc:test", name="npc", npcKey="test", nextbot="npc_zombie"},
    ["nextbot:bot"]={id="nextbot:bot", name="bot", nextbot="bot"},
    adam={id="adam", name="Adam", nextbot="entity_a_nb_stalker", pill="entity_a"}
}
local npcList = {test={Class="npc_zombie", KeyValues={skin="1"}, TotalSpawnFlags=19,
    Model="models/example.mdl", Weapons={"weapon_pistol"}, Skin=3}}
local monsters = {Resolve=function(id) return providers[id],"missing" end}
local gameState = {
    GetState=function() return {phase="active"} end,
    RegisterMonsterEntity=function(e) registered[e]=true end,
    MonsterDied=function() deaths=deaths+1 end,
    GetPlayer=function(p) if p==sf then return {role="special_forces",alive=true} end end
}
local env = setmetatable({
    RunQuest={Map={GetPoint=function() return "spawn" end}, Game=gameState, Monsters=monsters},
    table=setmetatable({Copy=RunQuest.Schema.Copy}, {__index=table}),
    hook={Add=function(_,name,fn) hooks[name]=fn end, Run=function() end},
    timer={Remove=function() end, Simple=function(_,fn) scheduled[#scheduled+1]=fn end},
    IsValid=function(e) return type(e)=="table" and e.valid==true end,
    CurTime=function() return 5 end,
    player={GetAll=function() return {host,sf} end},
    ents={Create=mockEntity}, pk_pills=pills, list={Get=function() return npcList end}
}, {__index=_G})
setfenv(assert(loadstring(source)),env)()
local function sfAttack(target)
    local damage = {amount=25, GetAttacker=function() return sf end, SetDamage=function(self,n) self.amount=n end}
    hooks["RunQuest.MonsterPolicy"](target,damage)
    return damage.amount
end
local ai = {monster_provider="npc:test", monster_control="ai", monster_health=888}
check("other Pills keep native attacks, accept SF damage and restore the player",function()
    assert(monsters.Start({monster_provider="pill:demo",monster_control="player",monster_health=777},host))
    drain()
    local status=monsters.GetStatus()
    assert(status.ready and status.provider=="pill:demo" and status.primaryAttack=="addon" and host:Health()==777)
    assert(registered[host] and registered[host.pill] and registered[host.pill.puppet])
    assert(host.pill:GetPillForm()=="demo" and host.pill.formTable==form and form.attack.func==nativeAttack)
    assert(not monsters.Start({monster_provider="bad"},host) and monsters.GetEntity()==host)
    assert(sfAttack(host)==25 and monsters.SetInvulnerable(true) and host.god and sfAttack(host)==0)
    monsters.Cleanup()
    assert(not host.god and not host.pill and host.hp==100 and host.EA_AnimTok==nil)
end)
check("NPC spawn variant retains server parameters and reports death exactly once",function()
    assert(monsters.Start(ai))
    drain()
    local npc=monsters.GetEntity()
    assert(npc.class=="npc_zombie" and npc.keys.spawnflags==19 and npc.keys.skin=="1")
    assert(npc.keys.additionalequipment=="weapon_pistol" and npc.relationship=="player D_HT 99")
    assert(npc.skin==3 and npc.model=="models/example.mdl" and npc.hp==888 and sfAttack(npc)==25)
    assert(npc.KillTarget==nativeAttack)
    hooks["RunQuest.MonsterDied"](npc)
    npc:Remove()
    drain()
    assert(deaths==1 and not monsters.GetEntity())
    assert(monsters.Respawn(ai))
    drain()
    assert(monsters.GetEntity()~=npc and monsters.GetEntity().class=="npc_zombie")
    monsters.Cleanup()
    drain()
    assert(deaths==1)
end)
check("NextBot keeps its attacks and delayed removal cannot kill a later monster",function()
    local cfg={monster_provider="nextbot:bot",monster_control="ai",monster_health=222}
    assert(monsters.Start(cfg))
    drain()
    local old=monsters.GetEntity()
    assert(old.KillTarget==nativeAttack and old.hp==222 and not old.relationship)
    old:Remove()
    assert(monsters.Start(ai))
    drain()
    assert(deaths==1 and monsters.GetEntity().class=="npc_zombie")
    monsters.GetEntity():Remove()
    drain()
    assert(deaths==2)
end)
check("Adam alone receives normalized attack overrides on individual instances",function()
    assert(monsters.Start({monster_provider="adam",monster_control="ai",monster_health=99}))
    drain()
    assert(monsters.GetEntity().KillTarget~=nativeAttack and monsters.GetStatus().primaryAttack=="normalized_strike")
    assert(monsters.Start({monster_provider="adam",monster_control="player",monster_health=88},host))
    drain()
    assert(host.pill.formTable~=form and host.pill.formTable.attack.func~=form.attack.func)
end)
