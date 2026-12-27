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
