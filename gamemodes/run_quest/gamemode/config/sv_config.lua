local RQ = RunQuest
local C = { ConVars = {} }
RQ.Config = C
local root = "run_quest/presets"
local listsPath="run_quest/current_lists.json"
file.CreateDir(root)
file.CreateDir(root.."/staging")
file.CreateDir(root.."/backups")
local function encode(f, value)
    if f.kind == "boolean" then return value and "1" or "0" end
    if f.kind == "list" then return util.TableToJSON(value, false) or "[]" end
    return tostring(value)
end
local saved=util.JSONToTable(file.Read(listsPath,"DATA") or "")
local storedLists=type(saved)=="table" and saved.schemaVersion==1 and type(saved.lists)=="table" and saved.lists or {}
local function validList(key,value)
    return type(value)=="table" and RQ.Schema.Validate({[key]=value})~=nil
end
local function saveLists(lists)
    local json=util.TableToJSON({schemaVersion=1,lists=lists},true)
    file.Write(listsPath,json)
    if file.Read(listsPath,"DATA")~=json then return false,"Не удалось сохранить списки снаряжения" end
    storedLists=RQ.Schema.Copy(lists)
    return true
end
local archive
local function recoverArchivedList(key)
    archive=archive or file.Read("cfg/server.vdf","GAME") or ""
    for line in archive:gmatch("[^\r\n]+") do
        local quoted=line:match('^%s*"rq_'..key..'"%s*(".*")%s*$')
        if quoted then
            -- VDF kept the complete escaped string while the ConVar loader truncated it.
            local outer=util.JSONToTable("["..quoted.."]")
            local value=type(outer)=="table" and type(outer[1])=="string" and util.JSONToTable(outer[1])
            if validList(key,value) then return value end
        end
    end
end
local initialLists={}
for _, f in ipairs(RQ.Schema.Fields) do
    local initial=f.default
    if f.kind=="list" then
        initial=validList(f.key,storedLists[f.key]) and storedLists[f.key] or recoverArchivedList(f.key) or f.default
        initialLists[f.key]=RQ.Schema.Copy(initial)
    end
    C.ConVars[f.key] = CreateConVar("rq_" .. f.key, encode(f, initial), f.kind=="list" and 0 or FCVAR_ARCHIVE,
        f.label, f.min, f.max)
    if f.kind=="list" and C.ConVars[f.key].RemoveFlags then C.ConVars[f.key]:RemoveFlags(FCVAR_ARCHIVE) end
    -- SetString preserves embedded quotes which the engine's default/archive path can truncate.
    if f.kind=="list" then C.ConVars[f.key]:SetString(encode(f,initial)) end
end
local listsSaved,listsError=saveLists(initialLists)
C.persistenceWarning=not listsSaved and listsError or nil
function C.Get()
    local raw,migrated = {},false
    for _, f in ipairs(RQ.Schema.Fields) do
        local cv = C.ConVars[f.key]
        if f.kind == "boolean" then raw[f.key] = cv:GetBool()
        elseif f.kind == "number" then raw[f.key] = cv:GetFloat()
        elseif f.kind == "list" then
            local value=util.JSONToTable(cv:GetString())
            if not validList(f.key,value) then
                value=validList(f.key,storedLists[f.key]) and RQ.Schema.Copy(storedLists[f.key]) or recoverArchivedList(f.key)
                if value then cv:SetString(encode(f,value)); migrated=true end
            end
            raw[f.key]=value or false
        else raw[f.key] = cv:GetString() end
    end
    local valid, errors = RQ.Schema.Validate(raw)
    if valid then
        if migrated then
            local lists={}; for _,f in ipairs(RQ.Schema.Fields) do if f.kind=="list" then lists[f.key]=valid[f.key] end end
            local ok,err=saveLists(lists); if not ok then return nil,err end
        end
        return valid
    end
    -- Bad console values never make it into a round. Report them, do not silently start.
    return nil, table.concat(errors, "; ")
end
local function checkProvider(settings)
    if not RQ.Monsters or not RQ.Monsters.Resolve then return true end
    return RQ.Monsters.Resolve(settings.monster_provider,settings.monster_control)
end
function C.Apply(settings)
    local valid, errors = RQ.Schema.Validate(settings)
    if not valid then return false, table.concat(errors, "; ") end
    local provider,reason=checkProvider(valid)
    if not provider then return false,reason end
    local lists={}; for _,f in ipairs(RQ.Schema.Fields) do if f.kind=="list" then lists[f.key]=valid[f.key] end end
    local saved,err=saveLists(lists); if not saved then return false,err end
    for _, f in ipairs(RQ.Schema.Fields) do C.ConVars[f.key]:SetString(encode(f, valid[f.key])) end
    return true
end
local function filename(name)
    if type(name) ~= "string" or #name < 1 or #name > 48 or not name:match("^[%w_%-]+$") then return nil end
    return root .. "/" .. name .. ".json"
end
function C.ListPresets()
    local names = file.Find(root .. "/*.json", "DATA") or {}
    local out = {}
    for _, name in ipairs(names) do out[#out+1] = name:sub(1, -6) end
    table.sort(out)
    return out
end
function C.SavePreset(name,draft)
    local path = filename(name)
    if not path then return false, "Имя пресета: латиница, цифры, _ или -, до 48 знаков" end
    local settings, err
    if draft~=nil then
        local errors
        settings,errors=RQ.Schema.Validate(draft)
        err=not settings and table.concat(errors,"; ") or nil
    else settings,err=C.Get() end
    if not settings then return false, err end
    local provider,reason=checkProvider(settings)
    if not provider then return false,reason end
    local data = {schemaVersion=1, name=name, settings=settings}
    local json = util.TableToJSON(data, true)
    local temporary=root.."/staging/"..name..".json"
    local backup=root.."/backups/"..name..".json"
    file.Write(temporary, json)
    if file.Read(temporary, "DATA") ~= json then return false, "Не удалось записать пресет" end
    if file.Exists(path, "DATA") then file.Write(backup, file.Read(path, "DATA")) end
    file.Delete(path)
    file.Rename(temporary, path)
    if file.Read(path,"DATA")~=json then return false,"Не удалось завершить запись пресета" end
    if draft~=nil then
        local applied,err=C.Apply(settings)
        if not applied then return false,"Пресет записан, но настройки не применены: "..tostring(err) end
    end
    return true, (draft~=nil and "Пресет сохранён и применён: " or "Пресет сохранён: ") .. name
end
function C.LoadPreset(name)
    local path = filename(name)
    if not path then return false, "Недопустимое имя пресета" end
    local data = util.JSONToTable(file.Read(path, "DATA") or "")
    if type(data) ~= "table" or data.schemaVersion ~= 1 then return false, "Неизвестный формат пресета" end
    local ok, err = C.Apply(data.settings)
    return ok, err or ("Пресет загружен: " .. name)
end
local function admin(ply) return not IsValid(ply) or ply:IsAdmin() end
concommand.Add("rq_preset_save", function(ply, _, args)
    if not admin(ply) then return end
    local ok, message = C.SavePreset(args[1])
    if IsValid(ply) then ply:ChatPrint(message or tostring(ok)) else print(message or tostring(ok)) end
end)
concommand.Add("rq_preset_load", function(ply, _, args)
    if not admin(ply) or (RQ.Game and RQ.Game.GetState():IsRunning()) then return end
    local ok, message = C.LoadPreset(args[1])
    if IsValid(ply) then ply:ChatPrint(message or tostring(ok)) else print(message or tostring(ok)) end
end)
