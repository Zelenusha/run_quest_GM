local RQ=RunQuest
RQ.ClientState=RQ.ClientState or {phase="preparation",players={},config=RQ.Schema.Defaults(),objectives={}}
RQ.RadarTargets=RQ.RadarTargets or {}
function RQ.SendAction(action,fields)
    local data=fields or {}
    if action=="request_catalog" then data.pillNames=RQ.Monsters.PillHints() end
    data.action=action; data.roundId=RQ.ClientState.roundId or 0
    net.Start("rq_action"); net.WriteTable(data); net.SendToServer()
end
net.Receive("rq_snapshot",function()
    local data=net.ReadTable()
    if data.roundId~=RQ.ClientState.roundId then
        RQ.RadarTargets={}; RQ.RadarReceivedAt=nil; RQ.RadarStatus=nil; RQ.RadarMode=nil
    end
    if not data.catalog then data.catalog=RQ.ClientState.catalog end
    RQ.ClientState=data
    RQ.SnapshotReceivedAt=CurTime()
    hook.Run("RunQuestSnapshot",data)
end)
net.Receive("rq_notice",function()
    local data=net.ReadTable()
    chat.AddText(Color(100,220,180),"[Run Quest] ",color_white,tostring(data.message or ""))
end)
net.Receive("rq_radar",function()
    local data=net.ReadTable()
    if data.roundId and data.roundId~=RQ.ClientState.roundId then return end
    RQ.RadarMode=data.mode or "position"
    RQ.RadarTargets=data.targets or data; RQ.RadarStatus=data.status; RQ.RadarReceivedAt=CurTime()
end)
net.Receive("rq_cargo_feedback",function()
    local data=net.ReadTable()
    if data.roundId~=RQ.ClientState.roundId or type(data.sequence)~="number" then return end
    local previous=RQ.CargoFeedback
    if previous and previous.roundId==data.roundId and data.sequence<=previous.sequence then return end
    data.expires=CurTime()+3; RQ.CargoFeedback=data
    RQ.ClientState.objectives.carried=data.carried or 0
    RQ.ClientState.objectives.delivered=data.delivered or 0
    if data.kind=="delivered" then surface.PlaySound("buttons/button9.wav") end
end)
local catalogTransfer
net.Receive("rq_catalog",function()
    local id,index,total,length=net.ReadUInt(32),net.ReadUInt(16),net.ReadUInt(16),net.ReadUInt(16)
    if total<1 or total>70 or index<1 or index>total or length>60000 then return end
    if not catalogTransfer or catalogTransfer.id~=id then catalogTransfer={id=id,chunks={},total=total,started=CurTime()} end
    local transfer=catalogTransfer
    if transfer.total~=total or CurTime()-transfer.started>30 then catalogTransfer=nil; return end
    transfer.chunks[index]=net.ReadData(length)
    for i=1,total do if not transfer.chunks[i] then return end end
    local json=util.Decompress(table.concat(transfer.chunks),8*1024*1024)
    local value=json and util.JSONToTable(json)
    if type(value)=="table" then
        RQ.Monsters.ApplyPillCategories(value.providers)
        RQ.ClientState.catalog=value; hook.Run("RunQuestSnapshot",RQ.ClientState)
    end
    catalogTransfer=nil
end)
hook.Add("InitPostEntity","RunQuest.InitialSnapshot",function() RQ.SendAction("request_snapshot") end)
concommand.Add("rq_drop_cargo",function() RQ.SendAction("drop_cargo") end)
function RQ.LocalRecord()
    for _,p in ipairs(RQ.ClientState.players or {}) do if p.id==RQ.ClientState.selfId then return p end end
end
