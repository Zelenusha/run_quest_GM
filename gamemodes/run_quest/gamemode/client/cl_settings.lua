local RQ=RunQuest
local window

local function monsterField(row,control,initial)
    local panel=vgui.Create("DPanel",row)
    local pick=vgui.Create("DButton",panel); pick:Dock(RIGHT); pick:SetWide(252)
    pick:SetText("Выбрать монстра из меню спавна…")
    local summary=vgui.Create("DLabel",panel); summary:Dock(FILL); summary:DockMargin(6,0,6,0)
    local selections={[control.RQValue]=initial}
    local popup
    function panel:GetRQValue()
        return selections[control.RQValue] or RQ.Schema.ByKey.monster_provider.default
    end
    function panel:RefreshSelection()
        local id=self:GetRQValue()
        local catalog=RQ.ClientState.catalog
        local providers=catalog and catalog.providers
        local name=id=="adam" and "Adam (Routine)" or id
        local available=false
        for _,entry in ipairs(providers or {}) do
            if entry.id==id then
                name=RQ.SpawnPicker.MonsterName(entry)
                available=entry.capabilities and entry.capabilities[control.RQValue]
                break
            end
        end
        local missing=providers and not available
        summary:SetTextColor(missing and Color(170,64,28) or Color(30,35,40))
        summary:SetText((missing and "Недоступно · " or "")..name)
        summary:SetTooltip(name.."\n"..id..(missing and "\nВыберите доступного монстра для этого режима управления." or ""))
    end
    local function closePicker()
        if IsValid(popup) then popup:Remove() end
    end
    panel.OnRemove=closePicker
    control.OnSelect=function(self,_,_,value)
        closePicker()
        self.RQValue=value
        panel:RefreshSelection()
    end
    pick.DoClick=function()
        local mode=control.RQValue
        popup=RQ.OpenMonsterPicker(mode,panel:GetRQValue(),function(id)
            if not IsValid(panel) or control.RQValue~=mode then return end
            selections[mode]=id
            panel:RefreshSelection()
        end)
    end
    panel:RefreshSelection()
    return panel
end

concommand.Add("rq_settings",function()
    if not LocalPlayer():IsAdmin() then chat.AddText("Настройки доступны администратору сервера"); return end
    if IsValid(window) then window:Remove() end
    RQ.SendAction("request_catalog")
    local frame=vgui.Create("DFrame"); window=frame
    frame:SetSize(math.min(1080,ScrW()-40),math.min(800,ScrH()-40)); frame:Center(); frame:SetTitle("Run Quest — настройки сервера"); frame:MakePopup()
    local bottom=vgui.Create("DPanel",frame); bottom:Dock(BOTTOM); bottom:SetTall(106)
    local info=vgui.Create("DLabel",bottom); info:Dock(TOP); info:SetTall(24); info:SetText("Настройки применяются между раундами. Сохранение пресета и запуск также применяют выбранные значения.")
    info:SetTextColor(Color(30,35,40))
    local buttons=vgui.Create("DPanel",bottom); buttons:Dock(TOP); buttons:SetTall(32)
    local controls={}; local settings=table.Copy(RQ.ClientState.config or RQ.Schema.Defaults())
    local function button(parent,text,fn)
        local b=vgui.Create("DButton",parent); b:Dock(LEFT); b:SetWide(160); b:SetText(text); b.DoClick=fn; return b
    end
    local function readDraft()
        local data={}
        for _,f in ipairs(RQ.Schema.Fields) do
            local ctl=controls[f.key]
            if ctl.GetRQValue then data[f.key]=ctl:GetRQValue()
            elseif f.kind=="boolean" then data[f.key]=ctl:GetChecked()
            elseif f.kind=="number" then data[f.key]=tonumber(ctl:GetValue())
            elseif f.kind=="enum" then data[f.key]=ctl.RQValue
            elseif f.kind=="list" then data[f.key]=util.JSONToTable(ctl:GetValue()) or false
            else data[f.key]=ctl:GetValue() end
        end
        local valid,errors=RQ.Schema.Validate(data)
        if not valid then Derma_Message(table.concat(errors,"\n"),"Ошибка","OK"); return end
        return valid
    end
    button(buttons,"Применить",function()
        local draft=readDraft(); if draft then RQ.SendAction("config_apply",{settings=draft}) end
    end)
    button(buttons,"Включить / ждать F4",function()
        local draft=readDraft(); if draft then RQ.SendAction("round_enable",{settings=draft}) end
    end)
    button(buttons,"Остановить",function() RQ.SendAction("round_stop") end)
    button(buttons,"Неуязвимый монстр",function() RQ.SendAction("monster_invulnerable",{enabled=true}) end)
    local presets=vgui.Create("DPanel",bottom); presets:Dock(TOP); presets:SetTall(32)
    local name=vgui.Create("DTextEntry",presets); name:Dock(LEFT); name:SetWide(200); name:SetPlaceholderText("Имя пресета: latin_123")
    button(presets,"Сохранить пресет",function()
        local draft=readDraft(); if draft then RQ.SendAction("preset_save",{name=name:GetValue(),settings=draft}) end
    end)
    button(presets,"Загрузить пресет",function() RQ.SendAction("preset_load",{name=name:GetValue()}); frame:Close() end)
    local sheet=vgui.Create("DPropertySheet",frame); sheet:Dock(FILL)
    local groups={}
    for _,f in ipairs(RQ.Schema.Fields) do
        if f.editor~="equipment" then
        if not groups[f.group] then local scroll=vgui.Create("DScrollPanel",sheet); groups[f.group]=scroll; sheet:AddSheet(f.group,scroll) end
        local row=vgui.Create("DPanel",groups[f.group]); row:Dock(TOP); row:DockMargin(4,4,4,0); row:SetTall(f.kind=="list" and 116 or 56)
        local label=vgui.Create("DLabel",row); label:Dock(TOP); label:SetTall(22); label:SetText(f.label)
        label:SetTextColor(Color(30,35,40))
        local ctl
        if f.key=="monster_provider" then
            ctl=monsterField(row,controls.monster_control,settings[f.key] or f.default)
        elseif f.key=="radar_targets" then
            row:SetTall(136); ctl=vgui.Create("DPanel",row)
            local choices={cargo="Предметы задания",generator="Генераторы",monster="Монстр",evacuation="Эвакуация"}
            local checkboxes={}; local selected={}
            for _,kind in ipairs(settings.radar_targets or {}) do selected[kind]=true end
            for _,kind in ipairs({"cargo","generator","monster","evacuation"}) do
                local checkbox=vgui.Create("DCheckBoxLabel",ctl); checkbox:Dock(TOP); checkbox:SetTall(26)
                checkbox:SetText(choices[kind]); checkbox:SetTextColor(Color(30,35,40)); checkbox:SetValue(selected[kind] and 1 or 0)
                checkboxes[kind]=checkbox
            end
            ctl.GetRQValue=function()
                local out={}
                for _,kind in ipairs({"cargo","generator","monster","evacuation"}) do if checkboxes[kind]:GetChecked() then out[#out+1]=kind end end
                return out
            end
        elseif f.kind=="boolean" then
            ctl=vgui.Create("DCheckBox",row); ctl:SetSize(20,20); ctl:SetPos(2,28)
            ctl:SetValue(settings[f.key] and 1 or 0)
        elseif f.key=="cargo_model" then
            local holder=vgui.Create("DPanel",row); holder:Dock(FILL)
            local pick=vgui.Create("DButton",holder); pick:Dock(RIGHT); pick:SetWide(155); pick:SetText("Выбрать проп…")
            ctl=vgui.Create("DTextEntry",holder); ctl:Dock(FILL); ctl:SetValue(settings[f.key]); ctl:SetEditable(false)
            local input=ctl
            pick.DoClick=function()
                RQ.OpenSpawnPicker("model",function(path)
                    if not IsValid(input) then return false end
                    input:SetValue(path); return true
                end)
            end
        elseif f.kind=="enum" then
            ctl=vgui.Create("DComboBox",row); ctl.RQValue=settings[f.key] or f.default
            for _,choice in ipairs(f.choices) do
                ctl:AddChoice(f.labels and f.labels[choice] or choice,choice,choice==ctl.RQValue)
            end
            ctl.OnSelect=function(self,_,_,value) self.RQValue=value end
        elseif f.kind=="number" then
            ctl=vgui.Create("DNumberWang",row); ctl:SetMinMax(f.min,f.max); ctl:SetDecimals(f.integer and 0 or 2); ctl:SetValue(settings[f.key])
        else
            ctl=vgui.Create("DTextEntry",row)
            if f.kind=="list" then ctl:SetMultiline(true); ctl:SetValue(util.TableToJSON(settings[f.key],true)) else ctl:SetValue(settings[f.key]) end
        end
        if f.kind~="boolean" and f.key~="cargo_model" then ctl:Dock(FILL) end
        controls[f.key]=ctl
        end
    end
    local equipment=RQ.CreateEquipmentEditor(sheet,settings)
    sheet:AddSheet("Снаряжение",equipment)
    for _,key in ipairs({"fists_enabled","runner_loadout","sf_loadout","world_items"}) do
        local valueKey=key
        controls[key]={GetRQValue=function() return equipment:GetValue(valueKey) end}
    end
    local catalog=vgui.Create("DPanel",sheet); sheet:AddSheet("Каталог / помощь",catalog)
    local help=vgui.Create("DTextEntry",catalog); help:Dock(FILL); help:SetMultiline(true); help:SetEditable(false)
    local function showCatalog(snapshot)
        if not IsValid(help) then return end
        local text={"Ручная расстановка (в консоли):","rq_point evacuation / dropoff / sf_spawn / runner_spawn / monster_spawn / safe_zone",
            "rq_place cargo | generator | world [class]","rq_layout_save default   /   rq_layout_load default",
            "Снаряжение выбирается во вкладке «Снаряжение»: поиск слева, выбранный набор справа.",
            "Двойной щелчок по предмету добавляет его. Патроны, количество и возрождение меняются в карточке предмета.",""}
        local cat=snapshot.catalog or {}
        text[#text+1]="Пресеты: "..table.concat(cat.presets or {},", ")
        help:SetText(table.concat(text,"\n"))
    end
    showCatalog(RQ.ClientState)
    local lastCatalog=RQ.ClientState.catalog
    hook.Add("RunQuestSnapshot","RunQuest.SettingsCatalog",function(s)
        if not IsValid(frame) then hook.Remove("RunQuestSnapshot","RunQuest.SettingsCatalog"); return end
        if s.catalog and s.catalog~=lastCatalog then
            equipment:SetCatalog(s.catalog)
            controls.monster_provider:RefreshSelection()
            lastCatalog=s.catalog
        end
        showCatalog(s)
    end)
end)
