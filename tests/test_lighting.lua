-- Isolate GLua doubles from the other suites that share this Lua interpreter.
local base="gamemodes/run_quest/gamemode/"
local function load(env,path)
    return setfenv(assert(loadstring(read_source(base..path))),env)()
end
local hooks,receivers,timers={},{},{}
local env=setmetatable({
    RunQuest={}, GM={},
    hook={Add=function(_,name,fn) hooks[name]=fn end},
    net={Receive=function(name,fn) receivers[name]=fn end,ReadTable=function() return {mode="night"} end},
    timer={Create=function(name,_,_,fn) timers[name]=fn end,Simple=function(_,fn) timers.join=fn end}
},{__index=_G})
local function test(name,fn)
    fn()
    print("PASS "..name)
end

test("night tint follows live snapshots before the HUD even without lightmaps or post-processing",function()
    local frames,in2D,refreshes=0,false,0
    env.hook.Add=function(event,name,fn) hooks[name]=fn; hooks[event]=fn end
    env.ScrW=function() return 1280 end
    env.ScrH=function() return 720 end
    env.cam={
        Start2D=function() assert(not in2D); in2D=true end,
        End2D=function() assert(in2D); in2D=false end
    }
    env.surface={
        SetDrawColor=function(r,g,b,a) assert(in2D and r<g and g<b and a>0 and a<255) end,
        DrawRect=function(x,y,w,h)
            assert(in2D and x==0 and y==0 and w==1280 and h==720)
            frames=frames+1
        end
    }
    env.render={RedownloadAllLightmaps=function() refreshes=refreshes+1 end}
    load(env,"players/sh_rules.lua")
    load(env,"environment/cl_environment.lua")
    local draw=assert(hooks.PreDrawHUD)
    draw()
    for _,phase in ipairs({"preparation","waiting","ended"}) do
        env.RunQuest.ClientState={phase=phase,config={lighting="night"}}
        draw()
    end
    assert(frames==0)
    -- A late join can first see extraction and never receive the initial lightmap packet.
    for _,phase in ipairs({"extraction","withdrawal","active"}) do
        env.RunQuest.ClientState={phase=phase,config={lighting="night"}}
        draw()
        assert(not in2D)
    end
    assert(frames==3)
    env.RunQuest.ClientState={phase="active",config={lighting="day"}}
    receivers.rq_lightmap()
    timers["RunQuest.LightRefresh1"]()
    draw()
    env.RunQuest.ClientState={phase="ended",config={lighting="night"}}
    timers["RunQuest.LightRefresh2"]()
    draw()
    assert(refreshes==2 and frames==3 and not in2D)
end)

test("maps without the construct lighting profile warn and leave their entities untouched",function()
    env.game={GetMap=function() return "other_map" end}
    env.ents={}
    load(env,"environment/sv_environment.lua")
    local ok,warning=env.RunQuest.Environment.Apply("night")
    assert(not ok and warning:find("фильтр",1,true))
    assert(not env.RunQuest.Environment.baseline)
    env.RunQuest.Environment.Restore()
end)

test("construct night restores original light, sky and sun after reload and refreshes late joiners",function()
    local pattern="j"
    local light={GetClass=function() return "light_environment" end,
        GetInternalVariable=function(_,key) if key=="m_iStyle" then return 33 end return pattern end,
        Fire=function(_,action,value) assert(action=="SetPattern"); pattern=value end}
    local sun={on=true,GetInternalVariable=function(self) return self.on end,
        Fire=function(self,action) self.on=action=="TurnOn" end}
    local sky=setmetatable({},{__index=function(_,method)
        local key=method:sub(4)
        if method:sub(1,3)=="Get" then return function(self) return rawget(self,key) or "original" end end
        return function(self,value) self[key]=value end
    end})
    env.Vector=function(x,y,z) return {x=x,y=y,z=z} end
    env.IsValid=function(entity) return entity~=nil end
    env.game.GetMap=function() return "gm_construct" end
    env.ents.FindByName=function() return {light} end
    env.ents.FindByClass=function(class) return {class=="env_skypaint" and sky or sun} end
    env.engine={LightStyle=function(style,v) assert(style==33 and v==pattern) end}
    local packet,recipient
    env.net.Start=function(name) assert(name=="rq_lightmap") end
    env.net.WriteTable=function(data) packet=data end
    env.net.Send=function(who) recipient=who end
    env.net.Broadcast=function() recipient="all" end
    local E=env.RunQuest.Environment
    assert(E.Apply("night") and not sun.on and pattern~="j" and sky.DrawStars==true)
    hooks.PlayerInitialSpawn("joiner")
    timers.join()
    assert(recipient=="joiner" and packet.mode=="night")
    load(env,"environment/sv_environment.lua")
    assert(env.RunQuest.Environment.Apply("day"))
    timers["RunQuest.LightPublish"]()
    assert(recipient=="all" and packet.mode=="day")
    assert(pattern=="j" and sun.on and not env.RunQuest.Environment.baseline)
    for _,value in pairs(sky) do assert(value=="original") end
end)
