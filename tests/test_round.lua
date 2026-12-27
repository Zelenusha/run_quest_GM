local base = "gamemodes/run_quest/gamemode/"
local function load(path) return assert(loadstring(read_source(base..path)))() end
local S = load("config/sh_schema.lua")
local R = load("core/sh_round.lua")
load("objectives/sh_puzzle.lua")
local count = 0
local function test(name, fn)
    fn()
    count = count+1
    print("PASS "..name)
end
local function game(changes,n)
    local c=S.Defaults()
    for k,v in pairs(changes or {}) do c[k]=v end
    c=assert(S.Validate(c))
    local r=R.new(c,function() return 1 end)
    for i=1,n or 3 do r:AddPlayer(tostring(i),"player"..i,true) end
    r:Enable()
    for i=1,n or 3 do r:Ready(tostring(i),0) end
    return r
end
test("schema defaults and forced respawn deadline",function()
    local c=assert(S.Validate({death_mode="respawn",use_round_timer=false}))
    assert(c.use_round_timer and c.round_duration>0)
    assert(not S.Validate({monster_health=0}))
    assert(not S.Validate({round_duration=0,death_mode="respawn"}))
    assert(not S.Validate({monster_control="unknown"}))
    assert(not S.Validate({cargo_model="models/../bad.mdl"}))
    assert(not S.Validate({world_items={{class="prop_x",count=0}}}))
    assert(not S.Validate({runner_loadout={{class="bad;quit"}}}))
    assert(not S.Validate({radar_targets={"secret"}}))
end)
test("two humans, all ready, first and subsequent rounds",function()
    local r=R.new(S.Defaults(),function() return 1 end)
    r:AddPlayer("1","a",true); r:Enable(); r:Ready("1",0)
    assert(r.phase=="waiting")
    r:AddPlayer("bot","b",false); assert(not r:TryStart())
    r:AddPlayer("2","c",true); r:Ready("2",0)
    assert(r.phase=="active" and r.monsterId=="1")
    r:Finish("test",true); r:Enable(); r:Ready("1",5)
    assert(r.phase=="waiting"); r:Ready("2",5)
    assert(r.phase=="active" and r.roundId==2)
end)
test("AI has no human monster",function()
    local r=game({monster_control="ai"},2)
    assert(r.monsterId==nil and r.players["1"].role=="runner")
end)
test("ordinary respawn cannot lose from temporary absence",function()
    local r=game({death_mode="respawn",round_duration=10,respawn_delay=3},2)
    r:Die("2",1); assert(r.phase=="active")
    r:Tick(4); assert(r.players["2"].alive)
    r:Tick(10); assert(r.phase=="ended" and r.players["1"].result=="win")
end)
test("all dead without any escape is monster victory in SF mode",function()
    local r=game({death_mode="special_forces"},3)
    r:Die("2",1); assert(r.phase=="active")
    r:Die("3",2)
    assert(r.phase=="ended" and r.reason=="no_runners" and r.players["1"].result=="win")
end)
test("mixed escape and death initiates withdrawal; escape win persists",function()
    local r=game({death_mode="special_forces",use_round_timer=true,round_duration=10},3)
    r:CompleteObjectives(); r:Escape("2")
    assert(r.players["2"].role=="special_forces" and r.players["2"].result=="win")
    r:Die("3",1); assert(r.phase=="withdrawal")
    r:Tick(10)
    assert(r.phase=="ended" and r.reason=="deadline" and r.players["2"].result=="win" and r.players["3"].result=="lose")
end)
test("last SF evacuation ends round, SF deaths respawn",function()
    local r=game({death_mode="special_forces",sf_respawn_delay=1},3)
    r:CompleteObjectives(); r:Escape("2"); r:Die("3",0)
    r:Tick(1); assert(r.players["3"].alive)
    r:Escape("2"); assert(r.phase=="withdrawal")
    r:Die("3",2); r:Tick(3); r:Escape("3")
    assert(r.phase=="ended" and r.players["3"].result=="win")
end)
test("late joins observe or become SF",function()
    local r=game(); assert(r:AddPlayer("4","late",true).role=="observer")
    r=game({death_mode="special_forces"}); assert(r:AddPlayer("4","late",true).role=="special_forces")
end)
test("monster disconnect is technical survivor victory",function()
    local r=game(); r:RemovePlayer("1")
    assert(r.phase=="ended" and r.reason=="monster_disconnected" and r.players["2"].result=="win")
end)
test("normalized hits and rescue",function()
    local r=game({runner_hits=2,death_mode="rescue"})
    assert(not r:Hit("2",0)); assert(r:Hit("2",1))
    assert(not r.players["2"].alive and r:Rescue("2"))
    assert(r.players["2"].alive and r.players["2"].hitsRemaining==2)
end)
test("objective gate and instant completion",function()
    local r=game(); assert(not r:Escape("2")); r:CompleteObjectives(); assert(r:Escape("2"))
    r=game({objective_finish="instant_win"}); r:CompleteObjectives()
    assert(r.phase=="ended" and r.players["2"].result=="win")
end)
test("puzzle generator solutions and invalid path rejection",function()
    local P=RunQuest.Puzzle
    for size=3,10 do
        for _,difficulty in ipairs({"easy","normal","hard"}) do
            for seed=1,20 do
                local b,solution=P.Generate(size,difficulty,seed)
                assert(P.Validate(b,solution))
                assert(not P.Validate(b,{}))
                local id=b.pairs[1].id
                solution[id][2]={x=999,y=999}
                assert(not P.Validate(b,solution))
            end
        end
    end
    local b={size=3,pairs={{id="a",a={x=1,y=1},b={x=2,y=1}}}}
    assert(P.Validate(b,{a={{x=1,y=1},{x=2,y=1}}})) -- unused cells allowed
end)
test("gamemode metadata preserves existing map categories",function()
    local metadata=read_source("gamemodes/run_quest/run_quest.txt")
    local patterns=assert(metadata:match('"maps"%s*"([^"]*)"'),"maps metadata missing")
    -- GMod getmaps.lua applies these patterns globally, even when Sandbox is selected.
    -- A mode may claim its own future rq_* maps, but must leave existing maps alone.
    for pattern in patterns:gmatch("[^|]+") do
        for _,name in ipairs({"gm_construct","gm_flatgrass","gm_flux","gm_novenka","gmod_test",
            "phys_test","ttt_test","de_dust2","custom_user_map"}) do
            assert(not name:find(pattern),"Run Quest stole a map category: "..name)
        end
    end
end)
print("Pure Lua regression groups: "..count.." OK")
