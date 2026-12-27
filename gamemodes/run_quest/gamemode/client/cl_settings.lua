local RQ=RunQuest
local window
concommand.Add("rq_settings",function()
    if not LocalPlayer():IsAdmin() then chat.AddText("Настройки доступны администратору сервера"); return end
    if IsValid(window) then window:Remove() end
    RQ.SendAction("request_catalog")
    local frame=vgui.Create("DFrame"); window=frame
    frame:SetSize(math.min(1080,ScrW()-40),math.min(800,ScrH()-40)); frame:Center(); frame:SetTitle("Run Quest — настройки сервера"); frame:MakePopup()
    local bottom=vgui.Create("DPanel",frame); bottom:Dock(BOTTOM); bottom:SetTall(106)
    local info=vgui.Create("DLabel",bottom); info:Dock(TOP); info:SetTall(24); info:SetText("Изменения применяются между раундами. Сначала примените настройки, затем сохраняйте пресет.")
    info:SetTextColor(Color(30,35,40))
    local buttons=vgui.Create("DPanel",bottom); buttons:Dock(TOP); buttons:SetTall(32)
    local controls={}; local settings=table.Copy(RQ.ClientState.config or RQ.Schema.Defaults())
    local function button(parent,text,fn)
        local b=vgui.Create("DButton",parent); b:Dock(LEFT); b:SetWide(160); b:SetText(text); b.DoClick=fn; return b
    end
    button(buttons,"Применить",function()
        local data={}
        for _,f in ipairs(RQ.Schema.Fields) do
            local ctl=controls[f.key]
            if f.kind=="boolean" then data[f.key]=ctl:GetChecked()
            elseif f.kind=="number" then data[f.key]=tonumber(ctl:GetValue())
            elseif f.kind=="enum" then data[f.key]=ctl.RQValue
            elseif f.kind=="list" then data[f.key]=util.JSONToTable(ctl:GetValue()) or false
            else data[f.key]=ctl:GetValue() end
        end
        local valid,errors=RQ.Schema.Validate(data)
        if not valid then Derma_Message(table.concat(errors,"\n"),"Ошибка","OK"); return end
        RQ.SendAction("config_apply",{settings=valid})
    end)
    button(buttons,"Включить / ждать F4",function() RQ.SendAction("round_enable") end)
    button(buttons,"Остановить",function() RQ.SendAction("round_stop") end)
    button(buttons,"Неуязвимый монстр",function() RQ.SendAction("monster_invulnerable",{enabled=true}) end)
    local presets=vgui.Create("DPanel",bottom); presets:Dock(TOP); presets:SetTall(32)
    local name=vgui.Create("DTextEntry",presets); name:Dock(LEFT); name:SetWide(200); name:SetPlaceholderText("Имя пресета: latin_123")
    button(presets,"Сохранить пресет",function() RQ.SendAction("preset_save",{name=name:GetValue()}) end)
    button(presets,"Загрузить пресет",function() RQ.SendAction("preset_load",{name=name:GetValue()}); frame:Close() end)
    local sheet=vgui.Create("DPropertySheet",frame); sheet:Dock(FILL)
    local groups={}
    for _,f in ipairs(RQ.Schema.Fields) do
        if not groups[f.group] then local scroll=vgui.Create("DScrollPanel",sheet); groups[f.group]=scroll; sheet:AddSheet(f.group,scroll) end
        local row=vgui.Create("DPanel",groups[f.group]); row:Dock(TOP); row:DockMargin(4,4,4,0); row:SetTall(f.kind=="list" and 116 or 56)
        local label=vgui.Create("DLabel",row); label:Dock(TOP); label:SetTall(22); label:SetText(f.label)
        label:SetTextColor(Color(30,35,40))
        local ctl
        if f.kind=="boolean" then ctl=vgui.Create("DCheckBox",row); ctl:SetValue(settings[f.key] and 1 or 0)
        elseif f.kind=="enum" then
            ctl=vgui.Create("DComboBox",row); ctl.RQValue=settings[f.key]
            for _,choice in ipairs(f.choices) do ctl:AddChoice(choice,choice,choice==settings[f.key]) end
            ctl.OnSelect=function(self,_,_,value) self.RQValue=value end
        elseif f.kind=="number" then
            ctl=vgui.Create("DNumberWang",row); ctl:SetMinMax(f.min,f.max); ctl:SetDecimals(f.integer and 0 or 2); ctl:SetValue(settings[f.key])
        else
            ctl=vgui.Create("DTextEntry",row)
            if f.kind=="list" then ctl:SetMultiline(true); ctl:SetValue(util.TableToJSON(settings[f.key],true)) else ctl:SetValue(settings[f.key]) end
        end
        ctl:Dock(FILL); controls[f.key]=ctl
    end
    local catalog=vgui.Create("DPanel",sheet); sheet:AddSheet("Каталог / помощь",catalog)
    local help=vgui.Create("DTextEntry",catalog); help:Dock(FILL); help:SetMultiline(true); help:SetEditable(false)
    local function showCatalog(snapshot)
        if not IsValid(help) then return end
        local text={"Ручная расстановка (в консоли):","rq_point evacuation / dropoff / sf_spawn / runner_spawn / monster_spawn / safe_zone",
            "rq_place cargo | generator | world [class]","rq_layout_save default   /   rq_layout_load default",
            "Снаряжение JSON: [{\"class\":\"weapon_smg1\",\"ammo\":90}]",
            "Предметы карты JSON: [{\"class\":\"item_battery\",\"count\":4,\"respawn\":30}]",""}
        local cat=snapshot.catalog or {}
        text[#text+1]="Пресеты: "..table.concat(cat.presets or {},", ")
        for _,kind in ipairs({"weapons","entities","models","providers"}) do
            text[#text+1]="\n"..kind..":"
            for _,entry in ipairs(cat[kind] or {}) do text[#text+1]=(entry.class or entry.path or entry.id or "?").." — "..tostring(entry.name or "") end
        end
        help:SetText(table.concat(text,"\n"))
    end
    showCatalog(RQ.ClientState)
    hook.Add("RunQuestSnapshot","RunQuest.SettingsCatalog",function(s) if IsValid(frame) then showCatalog(s) else hook.Remove("RunQuestSnapshot","RunQuest.SettingsCatalog") end end)
end)
