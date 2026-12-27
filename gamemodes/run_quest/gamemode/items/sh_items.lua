RunQuest = RunQuest or {}
RunQuest.Items = RunQuest.Items or {}
local Items = RunQuest.Items

local function className(value)
    return type(value) == "string" and #value <= 128 and value:match("^[%w_]+$") ~= nil
end
Items.IsClassName = className

local function registry(name)
    return list and list.Get and list.Get(name) or {}
end

local function modelValid(path)
    if type(path) ~= "string" or #path > 256 or not path:match("^models/.+%.mdl$") then return false end
    return not util or not util.IsValidModel or util.IsValidModel(path)
end
Items.IsModelPath = modelValid

function Items.GetCatalog()
    local result = { weapons = {}, entities = {}, models = {} }
    local seenWeapons, seenEntities, seenModels = {}, {}, {}
    local function addModel(path, name)
        if modelValid(path) and not seenModels[path] then
            seenModels[path] = true
            result.models[#result.models + 1] = { path = path, name = name or path }
        end
    end
    local function add(kind, class, data)
        if not className(class) then return end
        data = type(data) == "table" and data or {}
        local seen = kind == "weapons" and seenWeapons or seenEntities
        if seen[class] then return end
        seen[class] = true
        local name = data.PrintName or data.Name or data.name or class
        local model = data.WorldModel or data.Model or data.model
        result[kind][#result[kind] + 1] = { class = class, name = name, model = model, category = data.Category }
        addModel(model, name)
    end
    for class, data in pairs(registry("Weapon")) do
        if data.Spawnable ~= false then add("weapons", class, data) end
    end
    for _, data in pairs(weapons and weapons.GetList and weapons.GetList() or {}) do
        if data.Spawnable then add("weapons", data.ClassName or data.Class, data) end
    end
    for class, data in pairs(registry("SpawnableEntities")) do add("entities", class, data) end
    for class, stored in pairs(scripted_ents and scripted_ents.GetList and scripted_ents.GetList() or {}) do
        local data = stored.t or stored
        if data.Spawnable then add("entities", class, data) end
    end
    add("weapons","weapon_rq_radar",{PrintName="Радар Run Quest",WorldModel="models/weapons/w_slam.mdl",Category="Run Quest"})
    for name, path in pairs(player_manager and player_manager.AllValidModels and player_manager.AllValidModels() or {}) do
        addModel(path, name)
    end
    addModel("models/props_junk/gascan001a.mdl", "Gas can")
    addModel("models/props_junk/wood_crate001a.mdl", "Wood crate")
    for _, kind in ipairs({ "weapons", "entities", "models" }) do
        table.sort(result[kind], function(a, b) return (a.class or a.path) < (b.class or b.path) end)
    end
    return result
end

function Items.IsAvailable(class, weaponsOnly)
    if not className(class) then return false end
    local catalog = Items.GetCatalog()
    for _, entry in ipairs(catalog.weapons) do if entry.class == class then return true, "weapon" end end
    if not weaponsOnly then
        for _, entry in ipairs(catalog.entities) do if entry.class == class then return true, "entity" end end
    end
    return false
end
