local RQ=RunQuest
local ink=Color(30,38,45)
local titles={runner_loadout="Убегающие",sf_loadout="Спецназ",world_items="На карте"}
local hints={runner_loadout="С этим снаряжением убегающие начинают жизнь.",
    sf_loadout="Этот набор выдаётся спецназу при появлении и возрождении.",
    world_items="Эти предметы появляются на карте. Для ручной расстановки добавьте точки rq_place world."}
local function displayName(value)
    value=tostring(value or "")
    return language.GetPhrase(value:sub(1,1)=="#" and value:sub(2) or value)
end
local function label(parent,text,height)
    local node=vgui.Create("DLabel",parent)
    node:Dock(TOP); node:SetTall(height or 24); node:SetText(text); node:SetTextColor(ink)
    return node
end
function RQ.CreateEquipmentEditor(parent,settings)
    local panel=vgui.Create("DPanel",parent)
    local model=RQ.LoadoutEditor.new(settings,displayName)
    local fists=vgui.Create("DCheckBoxLabel",panel)
    fists:Dock(TOP); fists:DockMargin(8,4,8,4); fists:SetTall(24)
    fists:SetText(RQ.Schema.ByKey.fists_enabled.label); fists:SetTextColor(ink)
    fists:SetValue(settings.fists_enabled~=false and 1 or 0)
    fists:SetTooltip("Дополнительно к выбранным наборам. Если снять галочку, можно добавить «Кулаки» только нужной роли.")
    local tabs=vgui.Create("DPropertySheet",panel); tabs:Dock(FILL)
    local views={}
    local loaded=false
    local function build(key)
        local view=vgui.Create("DPanel",tabs)
        view:DockPadding(8,4,8,8)
        label(view,hints[key],36):SetWrap(true)
        local content=vgui.Create("DPanel",view); content:Dock(FILL)
        local left=vgui.Create("DPanel",content); left:Dock(LEFT); left:DockMargin(0,0,10,0)
        local right=vgui.Create("DPanel",content); right:Dock(FILL); right:DockPadding(6,0,6,0)
        content.PerformLayout=function(self,w) left:SetWide(math.floor(w*0.49)) end
        label(left,"Доступные предметы")
        local native=vgui.Create("DButton",left); native:Dock(TOP); native:SetTall(34); native:DockMargin(0,0,0,5)
        native:SetText(key=="world_items" and "Выбрать предмет из меню спавна…" or "Выбрать оружие из меню спавна…")
        local search=vgui.Create("DTextEntry",left); search:Dock(TOP); search:SetTall(30)
        search:SetPlaceholderText("Поиск по названию, аддону или классу…"); search:DockMargin(0,0,0,5)
        local categories=vgui.Create("DComboBox",left); categories:Dock(TOP); categories:SetTall(28); categories:DockMargin(0,0,0,5)
        local add=vgui.Create("DButton",left); add:Dock(BOTTOM); add:SetTall(34); add:SetText("Выберите предмет"); add:SetEnabled(false)
        local found=label(left,"Загружаем каталог…",22); found:Dock(BOTTOM)
        local list=vgui.Create("DListView",left); list:Dock(FILL); list:SetMultiSelect(false)
        list:AddColumn("Предмет"); list:AddColumn("Аддон / категория"):SetFixedWidth(150)
        local summary=label(right,"Выбранное снаряжение",28)
        local chosen=vgui.Create("DScrollPanel",right); chosen:Dock(FILL)
        local selected,category
        local refreshList,refreshChosen
        local function updateAdd()
            local exists=selected and model:Contains(key,selected.class)
            add:SetText(not selected and "Выберите предмет" or exists and "Уже в наборе" or "Добавить в набор →")
            add:SetEnabled(selected~=nil and not exists)
        end
        local function addSelected()
            if not selected then return end
            local ok,reason=model:Add(key,selected.class)
            if not ok then Derma_Message(reason,"Снаряжение","OK"); return end
            refreshChosen(); updateAdd()
        end
        add.DoClick=addSelected
        native.DoClick=function()
            RQ.OpenSpawnPicker(key=="world_items" and "world" or "weapon",function(class)
                if not IsValid(view) then return false end
                local ok,reason=model:Add(key,class)
                if not ok then Derma_Message(reason,"Выбор снаряжения","OK"); return false end
                refreshChosen(); updateAdd(); return true
            end)
        end
        list.OnRowSelected=function(_,_,line) selected=line.RQEntry; updateAdd() end
        list.DoDoubleClick=function(_,_,line) selected=line.RQEntry; addSelected() end
        refreshList=function()
            local current=selected and selected.class
            selected=nil; list:Clear()
            local entries=model:GetChoices(key,search:GetValue(),category)
            for _,entry in ipairs(entries) do
                local line=list:AddLine(entry.name,entry.category)
                line.RQEntry=entry; line:SetTooltip(entry.name.."\n"..entry.class.."\n"..entry.category)
                if entry.class==current then list:SelectItem(line); selected=entry end
            end
            found:SetText(loaded and ("Найдено: "..#entries.." · двойной щелчок добавляет предмет") or "Загружаем каталог…")
            updateAdd()
        end
        local function numberRow(parent,text,value,field,index,min,max,decimals)
            local row=vgui.Create("DPanel",parent); row:Dock(TOP); row:SetTall(27)
            local caption=vgui.Create("DLabel",row); caption:Dock(LEFT); caption:SetWide(155); caption:SetText(text); caption:SetTextColor(ink)
            caption:SetWrap(true)
            local input=vgui.Create("DNumberWang",row); input:Dock(FILL)
            input:SetMinMax(min,max); input:SetDecimals(decimals or 0); input:SetValue(value)
            input.OnValueChanged=function(self,value)
                local n=tonumber(value)
                if n then model:SetNumber(key,index,field,n) end
            end
            return input
        end
        refreshChosen=function()
            chosen:Clear()
            local rows=model:GetValue(key)
            summary:SetText((key=="world_items" and "Предметы на карте" or "Выбранное снаряжение").." · "..#rows)
            if #rows==0 then
                label(chosen,"Набор пуст. Добавьте предмет слева.",48):SetWrap(true)
            end
            for index,row in ipairs(rows) do
                local rowIndex=index
                local entry=model.entries[row.class]
                local card=vgui.Create("DPanel",chosen); card:Dock(TOP); card:SetTall(key=="world_items" and 102 or 76); card:DockMargin(0,0,0,6); card:DockPadding(4,4,4,4)
                local remove=vgui.Create("DButton",card); remove:Dock(RIGHT); remove:SetWide(60); remove:SetText("Убрать")
                remove.DoClick=function() model:Remove(key,rowIndex); refreshChosen(); updateAdd() end
                local icon
                if entry and type(entry.model)=="string" and entry.model:match("%.mdl$") then
                    icon=vgui.Create("SpawnIcon",card); icon:SetModel(entry.model)
                    icon:SetTooltip(entry.name)
                else icon=vgui.Create("DImage",card); icon:SetImage("icon16/package.png") end
                icon:Dock(LEFT); icon:SetWide(54); icon:DockMargin(0,0,6,0)
                local details=vgui.Create("DPanel",card); details:Dock(FILL)
                local title=label(details,entry and entry.name or row.class,24)
                title:SetTooltip(row.class)
                if loaded and not entry then
                    title:SetText("Недоступно: "..row.class); title:SetTextColor(Color(170,80,20))
                    title:SetTooltip("Аддон отсутствует или предмет больше не зарегистрирован. Можно убрать его из набора.")
                end
                if key=="world_items" then
                    numberRow(details,"Количество",row.count or 1,"count",rowIndex,1,100)
                    numberRow(details,"Возрождение, сек. (0 — нет)",row.respawn or 0,"respawn",rowIndex,0,86400,1)
                else
                    numberRow(details,"Запас патронов",row.ammo or 0,"ammo",rowIndex,0,10000):SetTooltip("Дополнительные патроны основного типа. Для предметов без патронов оставьте 0.")
                end
            end
        end
        search.OnValueChange=function() view.RQSearchAt=RealTime()+0.12 end
        view.Think=function()
            if view.RQSearchAt and RealTime()>=view.RQSearchAt then view.RQSearchAt=nil; refreshList() end
        end
        local function refresh()
            local values,seen={},{}
            for _,entry in ipairs(model:GetChoices(key,"")) do
                if not seen[entry.category] then seen[entry.category]=true; values[#values+1]=entry.category end
            end
            table.sort(values)
            if category and not seen[category] then category=nil end
            categories:Clear(); categories:AddChoice("Все аддоны", "",not category)
            for _,value in ipairs(values) do categories:AddChoice(value,value,value==category) end
            categories.OnSelect=function(_,_,_,value) category=value~="" and value or nil; refreshList() end
            refreshList(); refreshChosen()
        end
        refresh()
        tabs:AddSheet(titles[key],view)
        views[#views+1]=refresh
    end
    for _,key in ipairs({"runner_loadout","sf_loadout","world_items"}) do build(key) end
    function panel:SetCatalog(catalog)
        loaded=true; model:SetCatalog(catalog)
        for _,refresh in ipairs(views) do refresh() end
    end
    function panel:GetValue(key)
        if key=="fists_enabled" then return fists:GetChecked() end
        return model:GetValue(key)
    end
    if RQ.ClientState.catalog then panel:SetCatalog(RQ.ClientState.catalog) end
    return panel
end
