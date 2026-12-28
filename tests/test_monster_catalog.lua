-- Each case gets fresh server registries, independent of the other GLua suites.
local function test(name,run)
    local forms={
        entity_a={type="ply",printName="Adam"},
        shade={type="ply",printName="Тень",category="Ночные"},
        no_icon={type="ply",printName="Без значка"},
        crate={type="phys",printName="Crate"},
        hidden={type="ply"},
        ["bad;name"]={type="ply",printName="Invalid"}
    }
    local npcs={
        walker={Name="Zombie",Class="npc_zombie",Category="Undead"},
        stalker={Name="Hunter",Class="nb_hunter"},
        adam_alias={Class="entity_a_nb_stalker"},
        ["bad..key"]={Class="npc_zombie"},
        broken={}
    }
    local entities={
        entity_a_nb_stalker={t={Type="nextbot",Spawnable=true}},
        nb_hunter={t={Type="nextbot",Spawnable=true}},
        nb_fast={t={Type="nextbot",Spawnable=true,PrintName="Hunter"}},
        private={t={Type="nextbot",Spawnable=false}},
        prop={t={Type="anim",Spawnable=true}}
    }
    local function noSpawn() error("Catalog lookup must not trigger a transformation") end
    local env=setmetatable({
        RunQuest={},
        pk_pills={getPillTable=function(key) return forms[key] end,apply=noSpawn,getMappedEnt=noSpawn},
        file={Find=function(path,where)
            assert(path=="materials/pills/*.png" and where=="GAME")
            return {"entity_a.png","shade.png","crate.png","hidden.png","stale.png","bad;name.png"}
        end},
        list={Get=function(kind) assert(kind=="NPC"); return npcs end},
        scripted_ents={GetStored=function(key) return entities[key] end,GetList=function() return entities end}
    },{__index=_G})
    for _,path in ipairs({"config/sh_schema.lua","items/sh_loadout_editor.lua","monsters/sh_monsters.lua"}) do
        setfenv(assert(loadstring(read_source("gamemodes/run_quest/gamemode/"..path),path)),env)()
    end
    run(env.RunQuest.Monsters,env.RunQuest.Schema,forms,npcs,entities)
    print("PASS "..name)
end

local function ids(entries)
    local out={}
    for _,p in ipairs(entries) do out[#out+1]=p.id end
    return table.concat(out,",")
end

test("monster IDs preserve Adam presets and enforce kind, control and safe names",function(_,schema)
    assert(schema.Validate({}).monster_provider=="adam")
    assert(not schema.ValidMonsterId("adam","unknown"))
    for id,control in pairs({["pill:pack-1.2 Shade"]="player",["npc:walker"]="ai",["nextbot:nb_fast"]="ai"}) do
        local wrong=control=="ai" and "player" or "ai"
        assert(schema.ValidMonsterId("adam",control))
        assert(schema.ValidMonsterId(id,control) and not schema.ValidMonsterId(id,wrong))
        assert(schema.Validate({monster_control=control,monster_provider=id}).monster_provider==id)
        assert(not schema.Validate({monster_control=wrong,monster_provider=id}))
    end
    for _,id in ipairs({false,42,{},"","npc","pill:","npc: name","npc:name ","pill:a/b","npc:a..b",
        "pill:bad;name","pill:a\nb","npc:a:b","weapon:weapon_pistol","nextbot:"..string.rep("x",121)}) do
        assert(not schema.ValidMonsterId(id,"player") and not schema.ValidMonsterId(id,"ai"),tostring(id))
    end
end)

test("monster catalog merges Adam and NPC-listed NextBots without duplicate or unsupported entries",function(m)
    local all=m.GetProviders()
    assert(#all==5)
    assert(ids(m.Choices(all,"player"))=="adam,pill:shade")
    assert(ids(m.Choices(all,"ai"))=="adam,nextbot:nb_fast,npc:stalker,npc:walker")
    assert(m.Resolve("adam","player").pill=="entity_a")
    assert(m.Resolve("adam","ai").nextbot=="entity_a_nb_stalker")
    assert(m.Resolve("pill:shade","player").pill=="shade")
    local npc=m.Resolve("npc:walker","ai")
    assert(npc.npcKey=="walker" and npc.nextbot=="npc_zombie")
    assert(m.Resolve("nextbot:nb_fast","ai").nextbot=="nb_fast")
end)

test("monster search matches names, IDs, categories and NPC classes ignoring case and treating patterns literally",function(m)
    local all=m.GetProviders()
    assert(ids(m.Choices(all,"player","тЕНЬ"))=="pill:shade")
    assert(ids(m.Choices(all,"player","НОЧН"))=="pill:shade")
    assert(ids(m.Choices(all,"ai","NPC:WALK"))=="npc:walker")
    assert(ids(m.Choices(all,"ai","npc_ZOM"))=="npc:walker")
    assert(ids(m.Choices(all,"ai","hunter"))=="nextbot:nb_fast,npc:stalker")
    assert(#m.Choices(all,"player","hunter")==0 and #m.Choices(all,"ai","[")==0)
end)

test("Pills hints discover registered iconless forms once and cannot authorize fake forms",function(m)
    local all=m.GetProviders({"no_icon","no_icon","shade","entity_a","fake",false,{id="fake"},"crate","bad;name"})
    assert(#all==6)
    assert(ids(m.Choices(all,"player","без значка"))=="pill:no_icon")
    assert(m.Resolve("pill:no_icon","player").name=="Без значка")
    local hints={}
    for i=1,512 do hints[i]="shade" end
    hints[513]="no_icon"
    assert(#m.GetProviders(hints)==5)
end)

test("server rechecks monster type and registry even for previously listed selections",function(m,_,forms,npcs,entities)
    assert(#m.GetProviders()==5)
    forms.shade,npcs.walker,entities.nb_fast=nil,nil,nil
    for _,id in ipairs({"pill:shade","pill:fake","pill:hidden","pill:crate","pill:bad;name","pill:entity_a",
        "npc:walker","npc:npc_zombie","npc:broken","npc:adam_alias","nextbot:nb_fast","nextbot:private",
        "nextbot:prop","nextbot:entity_a_nb_stalker","prop_physics"}) do
        local provider,reason=m.Resolve(id,id:match("^pill:") and "player" or "ai")
        assert(not provider and type(reason)=="string" and #reason>0,id)
    end
    assert(not m.Resolve("npc:stalker","player"))
    assert(not m.Resolve("pill:no_icon","ai"))
    forms.entity_a=nil
    assert(not m.Resolve("adam","player") and m.Resolve("adam","ai"))
    assert(#m.Choices(m.GetProviders(),"player")==0)
end)
