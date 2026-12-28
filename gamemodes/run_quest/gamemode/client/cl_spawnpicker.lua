local RQ=RunQuest
RQ.SpawnPicker={}
local P=RQ.SpawnPicker
local function noAction() end

-- Stock search registers fixed global hook names and remembers the last content panel.
-- Do not redirect the real Q-menu search to this short-lived picker.
function P.PopulateLocal(content,hookName)
    local name="AddSearchContent_"..hookName
    local original=(hook.GetTable()[hookName] or {})[name]
    if original then hook.Remove(hookName,name) end
    local ok,err=xpcall(function() content:CallPopulateHook(hookName) end,debug.traceback)
    if original then hook.Add(hookName,name,original) end
    return ok,err
end

-- Bind only icons inside our own creation panel. The normal Q menu is untouched.
function P.CaptureTree(root,kind,onPick)
    if not IsValid(root) then return end
    local modelIcon=type(root.GetModelName)=="function"
    local contentIcon=type(root.GetSpawnName)=="function" and type(root.GetContentType)=="function"
    if modelIcon or contentIcon then
        root.RQPickerChoose=root.RQPickerChoose or function(self)
            local value
            if kind=="model" and modelIcon then value=self:GetModelName()
            elseif kind~="model" and contentIcon then value=self:GetSpawnName() end
            if type(value)=="string" and value~="" then onPick(value) end
        end
        root.DoClick=root.RQPickerChoose
        root.DoDoubleClick=root.RQPickerChoose
        root.DoRightClick=noAction; root.DoMiddleClick=noAction
        root.OpenMenu=noAction; root.OpenMenuExtra=noAction
        -- Native spawn icons are draggable into the world. Selection never starts a drag.
        root.OnMousePressed=function(self,key) if key==MOUSE_LEFT then self:RQPickerChoose() end end
        root.OnMouseReleased=noAction; root.OnMouseDoublePressed=noAction
    end
    for _,child in ipairs(root:GetChildren()) do P.CaptureTree(child,kind,onPick) end
end

local function pickerFrame(title)
    if IsValid(P.window) then P.window:Remove() end
    local frame=vgui.Create("DFrame"); P.window=frame
    frame:SetSize(math.min(1180,ScrW()-40),math.min(820,ScrH()-40)); frame:Center()
    frame:SetTitle(title)
    frame:SetSizable(true); frame:MakePopup()
    local hint=vgui.Create("DLabel",frame); hint:Dock(TOP); hint:SetTall(28)
    hint:SetText("Нажмите на нужную иконку, чтобы выбрать её для настроек."); hint:SetTextColor(color_white)
    return frame,hint
end

local function phrase(text)
    return language.GetPhrase(text:sub(1,1)=="#" and text:sub(2) or text)
end

function P.MonsterName(provider)
    return phrase(provider.name or provider.id)
end

-- A plain ContentIcon gives us the Q-menu appearance without installing the
-- click handlers that apply a Pill, spawn an NPC or open add-on menus.
local function monsterIcon(container,provider,control,selected,choose)
    local icon=vgui.Create("ContentIcon",container)
    local playerForm=control=="player"
    local class=playerForm and provider.pill or provider.nextbot
    local image=provider.icon
    if provider.id=="adam" and class then
        image=(playerForm and "pills/" or "entities/")..class..".png"
    end
    icon:SetContentType("rq_monster")
    icon:SetSpawnName(provider.id)
    icon:SetName(provider.name)
    icon:SetTooltip(provider.name.."\n"..provider.category.." · "..(class or provider.id))
    if image and image~="" then icon:SetMaterial(image) end
    if not icon.Image:GetMaterial() then
        local symbol=Material(playerForm and "icon16/pill.png" or "icon16/monkey.png")
        icon.Image.PaintAt=function(_,x,y,w,h)
            draw.RoundedBox(6,x,y,w,h,Color(41,54,67))
            surface.SetDrawColor(color_white); surface.SetMaterial(symbol)
            surface.DrawTexturedRect(x+w/2-8,y+h/2-25,16,16)
            draw.SimpleText(playerForm and "Pills" or "NPC","DermaDefaultBold",x+w/2,y+h/2,Color(165,218,235),TEXT_ALIGN_CENTER)
        end
    end
    if provider.id==selected then
        local tick=Material("icon16/accept.png")
        icon.PaintOver=function()
            surface.SetDrawColor(color_white); surface.SetMaterial(tick)
            surface.DrawTexturedRect(8,8,16,16)
        end
    end
    container:Add(icon)
    P.CaptureTree(icon,"monster",choose)
end

function RQ.OpenMonsterPicker(control,selected,onPick)
    if control~="player" and control~="ai" then return end
    local playerForm=control=="player"
    local frame,hint=pickerFrame(playerForm and "Выберите монстра · Игрок (Pills)" or "Выберите монстра · ИИ (NPC и NextBot)")
    local bar=vgui.Create("DPanel",frame); bar:Dock(TOP); bar:SetTall(30); bar:DockMargin(0,0,0,6)
    local reload=vgui.Create("DButton",bar); reload:Dock(RIGHT); reload:SetWide(124); reload:SetText("Обновить список")
    local input=vgui.Create("DTextEntry",bar); input:Dock(FILL); input:SetUpdateOnType(true)
    input:SetPlaceholderText("Поиск по названию, категории или классу…")
    local content=vgui.Create("SpawnmenuContentPanel",frame)
    if not IsValid(content) then
        frame:Remove(); Derma_Message("Дождитесь загрузки меню Sandbox и откройте настройки снова.","Выбор монстра","OK"); return
    end
    content:Dock(FILL)
    local tree=content.ContentNavBar.Tree
    tree.OnNodeSelected=noAction
    local results=vgui.Create("ContentContainer",content)
    results:SetTriggerSpawnlistChange(false)
    content:SwitchPanel(results)
    local catalog,category,providers
    local function choose(id)
        if IsValid(frame) and onPick(id)~=false then frame:Remove() end
    end
    local function show()
        results:Clear(); results:GetVBar():SetScroll(0)
        if not providers then hint:SetText("Загружаем список монстров с сервера…"); return end
        local count=0
        for _,entry in ipairs(RQ.Monsters.Choices(providers,control,input:GetValue())) do
            if not category or entry.category==category then
                monsterIcon(results,entry,control,selected,choose)
                count=count+1
            end
        end
        if #providers==0 then
            hint:SetText(playerForm and "Нет доступных превращений Pills. Проверьте аддоны сервера." or "На сервере нет доступных NPC или NextBot.")
        elseif count==0 then hint:SetText("Ничего не найдено. Измените запрос или выберите другую категорию.")
        else hint:SetText("Найдено монстров — "..count..". Нажмите на иконку, чтобы выбрать монстра для раунда.") end
    end
    local function update(data)
        catalog=data
        local available=data and data.providers
        providers=available and {} or nil
        local categories={}
        for _,entry in ipairs(RQ.Monsters.Choices(available or {},control,"")) do
            local item=table.Copy(entry)
            item.name=P.MonsterName(entry)
            item.category=phrase(entry.category or (playerForm and "Pills" or "NPC"))
            categories[item.category]=true
            providers[#providers+1]=item
        end
        if not categories[category] then category=nil end
        tree:Clear()
        local function addNode(label,key,image)
            local node=tree:AddNode(label,image)
            node.DoClick=function() category=key; show() end
            if key==category then tree:SetSelectedItem(node) end
        end
        addNode("Все монстры",nil,"icon16/application_view_tile.png")
        for name in SortedPairs(categories) do
            addNode(name,name,playerForm and "icon16/pill.png" or "icon16/monkey.png")
        end
        show()
    end
    input.OnValueChange=function(self) self.rqSearchAt=RealTime()+0.12 end
    input.OnEnter=function(self) self.rqSearchAt=nil; show() end
    bar.Think=function()
        if input.rqSearchAt and input.rqSearchAt<=RealTime() then input.rqSearchAt=nil; show() end
    end
    reload.DoClick=function() RQ.SendAction("request_catalog") end
    hook.Add("RunQuestSnapshot",frame,function(_,snapshot)
        if snapshot.catalog~=catalog then update(snapshot.catalog) end
    end)
    update(RQ.ClientState.catalog)
    if not providers then reload:DoClick() end
    return frame
end

function RQ.OpenSpawnPicker(kind,onPick)
    if kind~="model" and kind~="weapon" and kind~="world" then return end
    local frame=pickerFrame(kind=="model" and "Выберите проп" or "Выберите оружие или предмет")
    local sheet=vgui.Create("DPropertySheet",frame); sheet:Dock(FILL)
    local function choose(value)
        if not IsValid(frame) then return end
        if kind=="model" then
            value=value:gsub("\\","/")
            if not RQ.Items.IsModelPath(value) then Derma_Message("Эта модель недоступна.","Выбор пропа","OK"); return end
        end
        if onPick(value)~=false then frame:Remove() end
    end
    local function page(title,hookName,searchKind,icon)
        local content=vgui.Create("SpawnmenuContentPanel",sheet)
        if not IsValid(content) or not content.CallPopulateHook then
            frame:Remove(); Derma_Message("Меню спавна Sandbox ещё не загрузилось. Откройте настройки снова после загрузки карты.","Выбор предмета","OK"); return
        end
        if hookName=="PopulateContent" then
            content.OldSpawnlists=content.ContentNavBar.Tree:AddNode("#spawnmenu.category.browse","icon16/cog.png")
            if not next(spawnmenu.GetPropTable()) then hook.Call("PopulatePropMenu",GAMEMODE) end
        end
        local ok,err=P.PopulateLocal(content,hookName)
        if not ok then
            frame:Remove(); ErrorNoHalt("[Run Quest] spawn picker: "..tostring(err).."\n")
            Derma_Message("Не удалось загрузить каталог. Подробности есть в консоли.","Выбор предмета","OK"); return
        end
        local input=vgui.Create("DTextEntry",content); input:Dock(TOP); input:SetZPos(-1); input:SetTall(28)
        input:SetPlaceholderText("Поиск — введите название и нажмите Enter")
        local results=vgui.Create("ContentContainer",content)
        results:SetVisible(false); results:SetTriggerSpawnlistChange(false)
        input.OnEnter=function(self)
            local query=self:GetValue()
            if query=="" then return end
            local found=search.GetResults(query,searchKind,150) or {}
            for _,result in ipairs(found) do if IsValid(result.icon) then result.icon:SetParent(vgui.GetWorldPanel()) end end
            results:Clear()
            for _,result in ipairs(found) do
                if IsValid(result.icon) then results:Add(result.icon); P.CaptureTree(result.icon,kind,choose) end
            end
            content:SwitchPanel(results)
        end
        if content.OldSpawnlists then content.OldSpawnlists:MoveToFront(); content.OldSpawnlists:SetExpanded(true) end
        content.Think=function(self) P.CaptureTree(self,kind,choose) end
        P.CaptureTree(content,kind,choose)
        sheet:AddSheet(title,content,icon)
    end
    if kind=="model" then page("Пропы","PopulateContent",nil,"icon16/bricks.png")
    else
        page("Оружие","PopulateWeapons","weapons","icon16/gun.png")
        if kind=="world" and IsValid(frame) then page("Предметы","PopulateEntities","entities","icon16/package.png") end
    end
end
