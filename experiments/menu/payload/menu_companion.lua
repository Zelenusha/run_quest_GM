-- R0-MENU research spike. Included only by an explicitly installed menu bootstrap.
-- This does not load or execute third-party addon Lua, and is not the C1 config API.
if not MENU_DLL then return end

local DATA_DIR = "run_quest/menu_spike"
local PRESET_PATH = DATA_DIR .. "/preset.json"
local JS_PATH = "html/js/run_quest/menu_companion.js"
local attachedHTML

local function send(kind, value)
    if not IsValid(attachedHTML) then return end
    local json = util.TableToJSON({ kind = kind, value = value })
    attachedHTML:QueueJavascript("window.RQMenuSpike && window.RQMenuSpike.receive(" .. json .. ");")
end

local function classCandidates(folder)
    local files, directories = file.Find("lua/" .. folder .. "/*", "GAME")
    local result, seen = {}, {}
    local function add(name)
        if not name:match("^[%w_]+$") or seen[name] then return end
        seen[name] = true
        result[#result + 1] = name
    end
    for _, name in ipairs(files or {}) do
        if name:sub(-4) == ".lua" then add(name:sub(1, -5)) end
    end
    for _, name in ipairs(directories or {}) do
        local base = "lua/" .. folder .. "/" .. name .. "/"
        if file.Exists(base .. "shared.lua", "GAME") or file.Exists(base .. "init.lua", "GAME")
            or file.Exists(base .. "cl_init.lua", "GAME") then add(name) end
    end
    table.sort(result)
    return result
end

local function modelDirectory(value)
    if not isstring(value) or #value > 200 then return nil end
    value = value:Trim()
    if value:sub(1, 7) ~= "models/" or value:find("..", 1, true)
        or value:find("\\", 1, true) or value:find(":", 1, true) then return nil end
    if not value:match("^[%w_/%-%. ]+$") then return nil end
    if value:sub(-1) ~= "/" then value = value .. "/" end
    return value
end

local function validate(value)
    if not istable(value) then return nil, "Expected a preset object" end
    local model = value.model
    if not isstring(model) or not modelDirectory(model:match("^(.*)/") or "")
        or model:sub(-4) ~= ".mdl" or not file.Exists(model, "GAME") then
        return nil, "Choose an existing models/*.mdl file"
    end
    local addon = tostring(value.addonId or "")
    if #addon > 24 or (addon ~= "" and not addon:match("^%d+$")) then
        return nil, "Invalid Workshop ID"
    end
    local hp = tonumber(value.monsterHp)
    if not hp or hp ~= hp or hp < 1 or hp > 1000000 or hp ~= math.floor(hp) then
        return nil, "Monster HP must be an integer from 1 to 1000000 (spike limits)"
    end
    local result = {
        schemaVersion = 1,
        kind = "run_quest.menu.spike",
        gamemode = "run_quest",
        addonId = addon,
        model = model,
        monsterHp = hp
    }
    for _, key in ipairs({ "weaponCandidate", "entityCandidate" }) do
        local name = tostring(value[key] or "")
        if #name > 128 or (name ~= "" and not name:match("^[%w_]+$")) then
            return nil, "Invalid class candidate"
        end
        result[key] = name
    end
    return result
end

local function browse(directory)
    directory = modelDirectory(directory)
    if not directory then send("error", "Invalid model directory") return end
    local files, directories = file.Find(directory .. "*", "GAME")
    local models = {}
    for _, name in ipairs(files or {}) do
        if name:sub(-4) == ".mdl" then models[#models + 1] = directory .. name end
    end
    table.sort(models)
    table.sort(directories or {})
    send("models", { directory = directory, directories = directories or {}, models = models })
end

local function catalog()
    local addons = {}
    for _, value in ipairs(engine.GetAddons()) do
        addons[#addons + 1] = {
            id = tostring(value.wsid or ""),
            title = tostring(value.title or ""),
            mounted = value.mounted == true,
            downloaded = value.downloaded == true
        }
    end
    table.sort(addons, function(a, b) return a.title:lower() < b.title:lower() end)
    local current = util.JSONToTable(file.Read(PRESET_PATH, "DATA") or "")
    local preset = validate(current)
    send("catalog", {
        addons = addons,
        weaponCandidates = classCandidates("weapons"),
        entityCandidates = classCandidates("entities"),
        preset = preset or {},
        notice = "File candidates only; server registration and compatibility are unverified."
    })
    browse("models/props_junk/")
end

local function save(json)
    if not isstring(json) or #json > 16384 then send("error", "Preset too large") return end
    local value, reason = validate(util.JSONToTable(json))
    if not value then send("error", reason) return end
    local encoded = util.TableToJSON(value, true)
    file.CreateDir(DATA_DIR)
    file.Write(PRESET_PATH, encoded)
    if file.Read(PRESET_PATH, "DATA") ~= encoded then
        send("error", "Could not verify the saved preset")
        return
    end
    send("saved", { path = "data/" .. PRESET_PATH, preset = value })
end

local function attach()
    if not IsValid(pnlMainMenu) or not IsValid(pnlMainMenu.HTML) then return end
    if attachedHTML == pnlMainMenu.HTML then return end
    local script = file.Read(JS_PATH, "MOD")
    if not script then return end
    attachedHTML = pnlMainMenu.HTML
    attachedHTML:AddFunction("rqMenuSpike", "catalog", catalog)
    attachedHTML:AddFunction("rqMenuSpike", "browse", browse)
    attachedHTML:AddFunction("rqMenuSpike", "save", save)
    attachedHTML:QueueJavascript(script)
end

-- MainMenuPanel itself is created by timer.Simple(0), after menu.lua is included.
-- QueueJavascript waits for document readiness. Reattachment is needed for a new panel.
timer.Create("RunQuest.MenuSpike.Attach", 0.5, 0, attach)
hook.Add("MenuStart", "RunQuest.MenuSpike.Attach", attach)

-- StartGame is an observation point, not a cancellable validation gate.
-- Persist an explicit diagnostic snapshot only; this spike never starts a server itself.
hook.Add("StartGame", "RunQuest.MenuSpike.Start", function()
    if engine.ActiveGamemode() ~= "run_quest" then return end
    local value = validate(util.JSONToTable(file.Read(PRESET_PATH, "DATA") or ""))
    if not value then return end
    file.CreateDir(DATA_DIR)
    file.Write(DATA_DIR .. "/last_start.json", util.TableToJSON(value, true))
end)
