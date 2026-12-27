local RQ=RunQuest
local window,session
net.Receive("rq_puzzle_open",function()
    local data=net.ReadTable()
    if IsValid(window) then window:Remove() end
    session=data
    local frame=vgui.Create("DFrame"); window=frame
    frame:SetSize(640,750); frame:Center(); frame:SetTitle("Генератор · уровни "..data.completedLevels.."/"..data.totalLevels); frame:MakePopup()
    local label=vgui.Create("DLabel",frame); label:Dock(TOP); label:SetTall(44)
    label:SetText("Тяните линию от цветной точки к парной. ПКМ — очистить.\nСоедините все пары. Заполнять каждую клетку не обязательно.")
    local submit=vgui.Create("DButton",frame); submit:Dock(BOTTOM); submit:SetTall(38); submit:SetText("Проверить соединения")
    local grid=vgui.Create("DPanel",frame); grid:Dock(FILL)
    local paths,selected={},nil
    local function coord(panel)
        local x,y=panel:CursorPos(); local size=math.min(panel:GetWide(),panel:GetTall())/data.size
        x,y=math.floor(x/size)+1,math.floor(y/size)+1
        if x>=1 and y>=1 and x<=data.size and y<=data.size then return {x=x,y=y} end
    end
    local function equal(a,b) return a and b and a.x==b.x and a.y==b.y end
    grid.OnMousePressed=function(self,key)
        if key==MOUSE_RIGHT then paths={}; selected=nil; return end
        local cell=coord(self); if not cell then return end
        for _,pair in ipairs(data.pairs) do
            if equal(cell,pair.a) or equal(cell,pair.b) then selected=pair.id; paths[selected]={cell}; self:MouseCapture(true); return end
        end
    end
    grid.OnCursorMoved=function(self)
        if not selected then return end
        local cell=coord(self); local path=paths[selected]; if not cell then return end
        local last=path[#path]
        if equal(cell,path[#path-1]) then table.remove(path); return end
        if math.abs(cell.x-last.x)+math.abs(cell.y-last.y)~=1 then return end
        for _,line in pairs(paths) do for _,point in ipairs(line) do if equal(cell,point) then return end end end
        -- Endpoints belonging to other pairs are reserved even before drawing.
        for _,pair in ipairs(data.pairs) do if pair.id~=selected and (equal(cell,pair.a) or equal(cell,pair.b)) then return end end
        path[#path+1]=cell
    end
    grid.OnMouseReleased=function(self) selected=nil; self:MouseCapture(false) end
    grid.Paint=function(self,w,h)
        local size=math.min(w,h)/data.size
        surface.SetDrawColor(20,27,34); surface.DrawRect(0,0,w,h)
        surface.SetDrawColor(60,70,80)
        for i=0,data.size do surface.DrawLine(i*size,0,i*size,data.size*size); surface.DrawLine(0,i*size,data.size*size,i*size) end
        for _,pair in ipairs(data.pairs) do
            local c=pair.color; surface.SetDrawColor(c.r or c[1],c.g or c[2],c.b or c[3])
            local path=paths[pair.id] or {}
            for i=2,#path do
                local a,b=path[i-1],path[i]
                local x1,y1=(a.x-0.5)*size,(a.y-0.5)*size; local x2,y2=(b.x-0.5)*size,(b.y-0.5)*size
                surface.DrawRect(math.min(x1,x2)-5,math.min(y1,y2)-5,math.abs(x2-x1)+10,math.abs(y2-y1)+10)
            end
            for _,cell in ipairs({pair.a,pair.b}) do surface.DrawRect((cell.x-0.5)*size-12,(cell.y-0.5)*size-12,24,24) end
        end
    end
    submit.DoClick=function() RQ.SendAction("puzzle_submit",{sessionId=data.sessionId,paths=paths}) end
    frame.OnClose=function() RQ.SendAction("puzzle_close",{sessionId=data.sessionId}) end
end)
net.Receive("rq_puzzle_result",function()
    local result=net.ReadTable()
    if result.ok then
        if IsValid(window) then window:Remove() end
        chat.AddText(Color(100,240,160),"Уровень сохранён: "..result.completedLevels.."/"..result.totalLevels..". Нажмите E на генераторе для продолжения.")
    else chat.AddText(Color(255,140,110),"Соединения не приняты: "..tostring(result.reason)) end
end)
hook.Add("RunQuestSnapshot","RunQuest.ClosePuzzle",function(s)
    if IsValid(window) and session and (s.roundId~=session.roundId or s.phase=="ended" or s.phase=="preparation") then window:Remove() end
end)
