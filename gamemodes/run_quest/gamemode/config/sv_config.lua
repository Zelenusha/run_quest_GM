local RQ = RunQuest
local C = { ConVars = {} }
RQ.Config = C
local root = "run_quest/presets"
file.CreateDir(root)
file.CreateDir(root.."/staging")
file.CreateDir(root.."/backups")
local function encode(f, value)
    if f.kind == "boolean" then return value and "1" or "0" end
    if f.kind == "list" then return util.TableToJSON(value, false) or "[]" end
    return tostring(value)
end
for _, f in ipairs(RQ.Schema.Fields) do
    C.ConVars[f.key] = CreateConVar("rq_" .. f.key, encode(f, f.default), FCVAR_ARCHIVE,
        f.label, f.min, f.max)
end
function C.Get()
    local raw = {}
    for _, f in ipairs(RQ.Schema.Fields) do
        local cv = C.ConVars[f.key]
        if f.kind == "boolean" then raw[f.key] = cv:GetBool()
        elseif f.kind == "number" then raw[f.key] = cv:GetFloat()
        elseif f.kind == "list" then raw[f.key] = util.JSONToTable(cv:GetString()) or false
        else raw[f.key] = cv:GetString() end
    end
    local valid, errors = RQ.Schema.Validate(raw)
    if valid then return valid end
    -- Bad console values never make it into a round. Report them, do not silently start.
    return nil, table.concat(errors, "; ")
end
function C.Apply(settings)
    local valid, errors = RQ.Schema.Validate(settings)
    if not valid then return false, table.concat(errors, "; ") end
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
    if draft~=nil then C.Apply(settings) end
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
