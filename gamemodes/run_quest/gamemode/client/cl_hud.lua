local RQ=RunQuest
local phases={preparation="ПОДГОТОВКА",waiting="ОЖИДАНИЕ ГОТОВНОСТИ",active="ВЫПОЛНИТЕ ЗАДАНИЯ",extraction="ЭВАКУАЦИЯ ОТКРЫТА",withdrawal="СПЕЦНАЗ, ОТХОДИТЕ",ended="РАУНД ЗАВЕРШЁН"}
local roles={runner="Убегающий",monster="Монстр",observer="Наблюдатель",special_forces="Спецназ"}
surface.CreateFont("RQTitle",{font="Tahoma",size=24,weight=800})
surface.CreateFont("RQText",{font="Tahoma",size=18,weight=600})
hook.Add("HUDPaint","RunQuest.HUD",function()
    local s=RQ.ClientState; local p=RQ.LocalRecord(); local c=s.config or {}; local o=s.objectives or {}
    draw.RoundedBox(8,20,20,440,148,Color(10,18,23,220))
    draw.SimpleText("RUN QUEST · "..(phases[s.phase] or s.phase),"RQTitle",34,30,Color(105,230,190))
    draw.SimpleText((p and roles[p.role] or "Подключение…")..(p and p.role=="runner" and (" · Удары: "..tostring(p.hitsRemaining or 0)) or ""),"RQText",34,62,color_white)
    local text=""
    if c.objective_cargo then text="Предметы: "..(o.delivered or 0).."/"..(o.cargoTotal or c.cargo_count or 0).."   " end
    if c.objective_generators then text=text.."Генераторы: "..(o.generatorsDone or 0).."/"..(o.generatorTotal or c.generator_count or 0) end
    draw.SimpleText(text,"RQText",34,90,color_white)
    if s.deadline then
        local remain=math.max(0,math.ceil(s.deadline-CurTime()))
        draw.SimpleText(string.format("Время: %02d:%02d",math.floor(remain/60),remain%60),"RQText",34,118,Color(255,215,120))
    elseif (o.carried or 0)>0 then draw.SimpleText("Сбросить предмет: rq_drop_cargo","RQText",34,118,Color(255,215,120)) end
    if s.phase=="preparation" then
        draw.SimpleText("Администратор: rq_settings · rq_enable","RQText",24,182,color_white)
    elseif s.phase=="waiting" then
        draw.SimpleText("F4 — готовность · нужно минимум 2 человека","RQText",24,182,Color(255,220,120))
        local y=210
        for _,r in ipairs(s.players or {}) do
            if r.connected and r.human then draw.SimpleText((r.ready and "[ГОТОВ] " or "[ЖДЁМ] ")..r.name,"RQText",24,y,r.ready and Color(100,235,150) or color_white); y=y+24 end
        end
    elseif s.phase=="ended" and p then
        draw.SimpleText(p.result=="win" and "ВЫ ПОБЕДИЛИ" or "ВЫ ПРОИГРАЛИ","RQTitle",ScrW()/2,ScrH()*0.32,p.result=="win" and Color(100,235,150) or Color(250,110,110),TEXT_ALIGN_CENTER)
        draw.SimpleText("Следующий раунд: администратор rq_enable, затем все F4","RQText",ScrW()/2,ScrH()*0.32+36,color_white,TEXT_ALIGN_CENTER)
    end
    local e=s.evacuation or {}
    local running=s.phase=="active" or s.phase=="extraction" or s.phase=="withdrawal"
    if running and p and p.alive and (p.role=="runner" or p.role=="special_forces") then
        local count=o.carried or 0
        local x,y=ScrW()-320,ScrH()-210
        draw.RoundedBox(8,x,y,300,76,Color(10,18,23,225))
        local title=c.carry_mode=="hands" and "В руках" or "В инвентаре"
        draw.SimpleText(title..": "..count.." / "..tostring(c.carry_mode=="hands" and 1 or c.carry_limit or 1),"RQTitle",x+14,y+10,count>0 and Color(255,220,110) or color_white)
        draw.SimpleText(count>0 and "Несите предметы к точке сдачи" or "Предметов задания нет","RQText",x+14,y+45,Color(190,205,210))
    end
    local receipt=RQ.CargoFeedback
    if receipt and receipt.roundId==s.roundId and receipt.expires>CurTime() then
        local messages={picked_up="Предмет подобран",dropped="Предмет сброшен",delivered="Предмет сдан!"}
        local text=messages[receipt.kind] or "Инвентарь обновлён"
        if receipt.kind=="delivered" then text=text.."  "..receipt.delivered.." / "..receipt.total end
        draw.RoundedBox(6,ScrW()/2-210,ScrH()-270,420,48,Color(10,35,28,230))
        draw.SimpleText(text,"RQTitle",ScrW()/2,ScrH()-246,Color(125,245,175),TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
    end
    if (e.progress or 0)>0 then
        local f=math.Clamp(e.progress/math.max(e.duration or 1,0.01),0,1)
        draw.RoundedBox(4,ScrW()/2-180,ScrH()-120,360,36,Color(10,20,25,230))
        draw.RoundedBox(4,ScrW()/2-178,ScrH()-118,356*f,32,Color(30,150,115))
        draw.SimpleText("Эвакуация · не покидайте зону","RQText",ScrW()/2,ScrH()-103,color_white,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
    end
end)
hook.Add("PostDrawTranslucentRenderables","RunQuest.GoalZones",function()
    local s=RQ.ClientState
    local e=s.evacuation
    if e and isvector(e.position) and (s.phase=="extraction" or s.phase=="withdrawal" or s.phase=="preparation" or s.phase=="waiting") then
        render.DrawWireframeSphere(e.position+Vector(0,0,20),(s.config or {}).evacuation_radius or 160,24,12,Color(75,220,155),true)
    end
    local c=s.config or {}
    if c.generator_signal=="marker" or c.generator_signal=="both" then
        for _,ent in ipairs(ents.FindByClass("rq_generator")) do
            if ent:GetNW2Bool("rq_signalling",false) then
                local pos=ent:GetPos()+Vector(0,0,70); local screen=pos:ToScreen()
                if screen.visible then cam.Start2D(); draw.SimpleText("ГЕНЕРАТОР","RQText",screen.x,screen.y,Color(255,190,80),TEXT_ALIGN_CENTER); cam.End2D() end
            end
        end
    end
end)
