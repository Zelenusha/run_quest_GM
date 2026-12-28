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

function RQ.OpenSpawnPicker(kind,onPick)
    if kind~="model" and kind~="weapon" and kind~="world" then return end
    if IsValid(P.window) then P.window:Remove() end
    local frame=vgui.Create("DFrame"); P.window=frame
    frame:SetSize(math.min(1180,ScrW()-40),math.min(820,ScrH()-40)); frame:Center()
    frame:SetTitle(kind=="model" and "Выберите проп" or "Выберите оружие или предмет")
    frame:SetSizable(true); frame:MakePopup()
    local hint=vgui.Create("DLabel",frame); hint:Dock(TOP); hint:SetTall(28)
    hint:SetText("Нажмите на нужную иконку, чтобы выбрать её для настроек."); hint:SetTextColor(Color(35,42,50))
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
