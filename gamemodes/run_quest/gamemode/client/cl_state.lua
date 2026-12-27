local RQ=RunQuest
RQ.ClientState={phase="preparation",players={},config=RQ.Schema.Defaults(),objectives={}}
RQ.RadarTargets={}
function RQ.SendAction(action,fields)
    local data=fields or {}
    data.action=action; data.roundId=RQ.ClientState.roundId or 0
    net.Start("rq_action"); net.WriteTable(data); net.SendToServer()
end
net.Receive("rq_snapshot",function()
    local data=net.ReadTable()
    if not data.catalog then data.catalog=RQ.ClientState.catalog end
    RQ.ClientState=data
    RQ.SnapshotReceivedAt=CurTime()
    hook.Run("RunQuestSnapshot",data)
end)
net.Receive("rq_notice",function()
    local data=net.ReadTable()
    chat.AddText(Color(100,220,180),"[Run Quest] ",color_white,tostring(data.message or ""))
end)
net.Receive("rq_radar",function() RQ.RadarTargets=net.ReadTable(); RQ.RadarReceivedAt=CurTime() end)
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
    if type(value)=="table" then RQ.ClientState.catalog=value; hook.Run("RunQuestSnapshot",RQ.ClientState) end
    catalogTransfer=nil
end)
hook.Add("InitPostEntity","RunQuest.InitialSnapshot",function() RQ.SendAction("request_snapshot") end)
concommand.Add("rq_drop_cargo",function() RQ.SendAction("drop_cargo") end)
function RQ.LocalRecord()
    for _,p in ipairs(RQ.ClientState.players or {}) do if p.id==RQ.ClientState.selfId then return p end end
end
