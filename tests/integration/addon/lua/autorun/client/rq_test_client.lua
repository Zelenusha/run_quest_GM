if engine.ActiveGamemode()~="run_quest" then return end
local function findIcon(panel,id)
    if panel.GetContentType and panel:GetContentType()=="rq_monster" and panel:GetSpawnName()==id then return panel end
    for _,child in ipairs(panel:GetChildren()) do
        local found=findIcon(child,id)
        if found then return found end
    end
end
local function checkPicker(mode,id)
    local selection
    local frame=RunQuest.OpenMonsterPicker(mode,"adam",function(value) selection=value end)
    local icon=findIcon(frame,id)
    if not IsValid(icon) then frame:Remove(); error("missing picker icon "..id) end
    icon:OnMousePressed(MOUSE_RIGHT)
    assert(not selection)
    icon:OnMousePressed(MOUSE_LEFT)
    assert(selection==id)
    print("[RQ TEST CLIENT] PASS monster icon chooses "..id)
end
local function testPickers()
    local providers=RunQuest.ClientState.catalog.providers
    local hints=RunQuest.Monsters.PillHints() or {}
    print("[RQ TEST CLIENT] monster catalog providers="..#providers.." Pill hints="..#hints)
    local before=#ents.FindByClass("npc_zombie")
    local costume=pk_pills.getMappedEnt(LocalPlayer())
    checkPicker("player","pill:zombie")
    checkPicker("ai","npc:npc_zombie")
    timer.Simple(0.5,function()
        assert(before==#ents.FindByClass("npc_zombie") and costume==pk_pills.getMappedEnt(LocalPlayer()))
        print("[RQ TEST CLIENT] PASS no transformation or NPC spawned by picker")
    end)
end
local reported
hook.Add("RunQuestSnapshot","RQ.TestCatalogAck",function(snapshot)
    if not snapshot.catalog or reported==snapshot.catalog then return end
    reported=snapshot.catalog
    net.Start("rq_test_ack")
    net.WriteUInt(#(snapshot.catalog.weapons or {}),16)
    net.WriteUInt(#(snapshot.catalog.entities or {}),16)
    net.WriteUInt(#(snapshot.catalog.models or {}),16)
    net.SendToServer()
    timer.Simple(0,testPickers)
end)
-- Compare actual backbuffer samples immediately before and after our own HUD
-- hook on one frame. Keep the normal hook order and restore it immediately.
local nightChecked
local function brightness()
    render.CapturePixels()
    local total=0
    for i=1,7 do
        for j=1,5 do
            local r,g,b=render.ReadPixel(math.floor(i*ScrW()/8),math.floor(j*ScrH()/6))
            total=total+r+g+b
        end
    end
    return total
end
hook.Add("RunQuestSnapshot","RQ.TestNight",function(state)
    if state.phase~="active" or state.config.lighting~="night" or nightChecked==state.roundId then return end
    nightChecked=state.roundId
    local hud=hook.GetTable().PreDrawHUD
    local original=hud and hud["RunQuest.Night"]
    if not original then print("[RQ TEST CLIENT] FAIL missing night hook"); return end
    hook.Add("PreDrawHUD","RunQuest.Night",function()
        hook.Add("PreDrawHUD","RunQuest.Night",original)
        local before=brightness()
        original()
        local after=brightness()
        print("[RQ TEST CLIENT] "..(after<before and "PASS" or "CHECK").." night frame brightness "..before.." -> "..after)
    end)
end)
local checkedRound
hook.Add("PostDrawViewModel","RQ.TestDirection",function(_,ply,weapon)
    if not IsValid(weapon) or weapon:GetClass()~="weapon_rq_radar" or ply~=LocalPlayer() then return end
    local state=RunQuest.ClientState
    if not state or state.roundId==checkedRound or RunQuest.RadarMode~="direction" then return end
    local targets=RunQuest.RadarTargets
    if not targets or #targets~=2 or not RunQuest.RadarMath or not RunQuest.RadarMath.Pointers then return end
    for _,target in ipairs(targets) do
        if target.pos or type(target.bearing)~="number" then return end
    end
    local pointers=RunQuest.RadarMath.Pointers(targets)
    local count=0
    for _,pointer in ipairs(pointers) do count=count+pointer.count end
    if count~=#targets then return end
    checkedRound=state.roundId
    print("[RQ TEST CLIENT] PASS equipped radar received both bearings during viewmodel draw")
end)
