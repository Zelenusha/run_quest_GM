if engine.ActiveGamemode()~="run_quest" then return end
local reported=false
hook.Add("RunQuestSnapshot","RQ.TestCatalogAck",function(snapshot)
    if reported or not snapshot.catalog then return end
    reported=true
    net.Start("rq_test_ack")
    net.WriteUInt(#(snapshot.catalog.weapons or {}),16)
    net.WriteUInt(#(snapshot.catalog.entities or {}),16)
    net.WriteUInt(#(snapshot.catalog.models or {}),16)
    net.SendToServer()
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
