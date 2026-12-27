RunQuest = RunQuest or {}
RunQuest.Map = RunQuest.Map or {}
local RQ, M = RunQuest, RunQuest.Map
local POINTS = { evacuation = true, dropoff = true, sf_spawn = true, runner_spawn = true,
    monster_spawn = true, safe_zone = true }
local SPAWNS = { "info_player_start", "info_player_deathmatch", "info_player_counterterrorist", "info_player_terrorist" }

local function finite(number)
    return type(number) == "number" and number == number and math.abs(number) <= 32768
end
local function vector(value)
    if isvector(value) then return value end
    if type(value) ~= "table" then return nil end
    local x, y, z = value.x or value[1], value.y or value[2], value.z or value[3]
    if not finite(x) or not finite(y) or not finite(z) then return nil end
    return Vector(x, y, z)
end
local function position(value)
    local v = vector(value)
    return v and { x = v.x, y = v.y, z = v.z } or nil
end
local function makeLayout()
    return { schemaVersion = 1, map = game.GetMap(), points = {}, cargo = {}, generators = {}, world = {} }
end
function M.GetLayout()
    if not M.layout or M.layout.map ~= game.GetMap() then M.layout = makeLayout() end
    return M.layout
end
function M.GetPoint(name)
    return vector(M.GetLayout().points[name])
end
function M.ToVector(value) return vector(value) end

function M.ValidatePosition(value)
    local point = vector(value)
    if not point or not util.IsInWorld(point) then return false, "Точка за пределами карты" end
    local trace = util.TraceHull({ start = point + Vector(0, 0, 4), endpos = point + Vector(0, 0, 4),
        mins = Vector(-16, -16, 0), maxs = Vector(16, 16, 72), mask = MASK_PLAYERSOLID,
        filter = player.GetAll() })
    if trace.StartSolid or trace.AllSolid or trace.Hit then return false, "Точка занята геометрией" end
    if bit.band(util.PointContents(point + Vector(0, 0, 16)), CONTENTS_WATER) ~= 0 then
        return false, "Точка находится в воде"
    end
    return true
end

local function spawnPositions()
    local result = {}
    for _, class in ipairs(SPAWNS) do
        for _, entity in ipairs(ents.FindByClass(class)) do result[#result + 1] = entity:GetPos() end
    end
    return result
end
local function grounded(point)
    local trace = util.TraceLine({ start = point + Vector(0, 0, 64), endpos = point - Vector(0, 0, 192),
        mask = MASK_SOLID_BRUSHONLY })
    if not trace.Hit or trace.StartSolid or trace.HitNormal.z < 0.7 then return nil end
    local candidate = trace.HitPos + Vector(0, 0, 4)
    if M.ValidatePosition(candidate) then return candidate end
end

local function autoCandidates(spawns)
    local result, areas = {}, navmesh.GetAllNavAreas()
    if #areas > 0 and spawns[1] then
        -- Use only the connected component reachable from a map spawn.
        local root, distance
        for _, area in ipairs(areas) do
            local current = area:GetCenter():DistToSqr(spawns[1])
            if not distance or current < distance then root, distance = area, current end
        end
        local queue, visited, cursor = { root }, { [root:GetID()] = true }, 1
        while cursor <= #queue and cursor <= 12000 do
            local area = queue[cursor]
            cursor = cursor + 1
            local point = grounded(area:GetCenter())
            if point then result[#result + 1] = point end
            for _, nextArea in ipairs(area:GetAdjacentAreas()) do
                if not visited[nextArea:GetID()] then
                    visited[nextArea:GetID()] = true
                    queue[#queue + 1] = nextArea
                end
            end
        end
    end
    -- On maps without a navmesh, cautiously probe near actual player spawns.
    if #result == 0 then
        for _, origin in ipairs(spawns) do
            for _, offset in ipairs({ Vector(0, 0, 0), Vector(160, 0, 0), Vector(-160, 0, 0),
                Vector(0, 160, 0), Vector(0, -160, 0) }) do
                local point = grounded(origin + offset)
                if point then
                    local trace = util.TraceLine({ start = origin + Vector(0, 0, 36), endpos = point + Vector(0, 0, 36),
                        mask = MASK_SOLID_BRUSHONLY })
                    if not trace.Hit then result[#result + 1] = point end
                end
            end
        end
    end
    return result
end

local function generate(config)
    local spawns = spawnPositions()
    if not spawns[1] then return false, "На карте не найдены стандартные точки появления" end
    local candidates = autoCandidates(spawns)
    if #candidates == 0 then return false, "Не найдены свободные доступные площадки" end
    table.sort(candidates, function(a, b) return a:DistToSqr(spawns[1]) < b:DistToSqr(spawns[1]) end)
    local layout = makeLayout()
    local home = grounded(spawns[1]) or candidates[1]
    for _, name in ipairs({ "runner_spawn", "sf_spawn", "safe_zone", "dropoff", "evacuation" }) do
        layout.points[name] = position(home)
    end
    layout.points.monster_spawn = position(candidates[#candidates])
    local used = { home }
    local function selectPoints(count)
        local selected = {}
        -- Spread picks over the candidate list; never place two goals together.
        for step = 1, #candidates do
            local index = ((step - 1 + math.floor(#candidates / 3)) % #candidates) + 1
            local point, free = candidates[index], true
            for _, previous in ipairs(used) do
                if point:DistToSqr(previous) < 128 * 128 then free = false break end
            end
            if free then
                selected[#selected + 1] = { pos = position(point), ang = { p = 0, y = 0, r = 0 } }
                used[#used + 1] = point
                if #selected == count then return selected end
            end
        end
        return selected
    end
    local cargoCount = config.objective_cargo and (config.cargo_count or 1) or 0
    local generatorCount = config.objective_generators and (config.generator_count or 1) or 0
    layout.cargo = cargoCount > 0 and selectPoints(cargoCount) or {}
    layout.generators = generatorCount > 0 and selectPoints(generatorCount) or {}
    if #layout.cargo < cargoCount or #layout.generators < generatorCount then
        return false, "Недостаточно свободных площадок для выбранного количества целей; используйте ручную расстановку"
    end
    local worldCount = 0
    for _, item in ipairs(config.world_items or {}) do worldCount = math.min(128, worldCount + (item.count or 0)) end
    layout.world = worldCount > 0 and selectPoints(worldCount) or {}
    M.layout = layout
    return true
end

function M.Validate(config)
    local layout = M.GetLayout()
    local required = {}
    if config.objective_finish == "evacuate" then required[#required + 1] = "evacuation" end
    if config.objective_cargo then required[#required + 1] = "dropoff" end
    if config.death_mode == "special_forces" then required[#required + 1] = "sf_spawn" end
    if config.death_mode == "rescue" and config.rescue_mode == "safe_zone" then required[#required + 1] = "safe_zone" end
    for _, name in ipairs(required) do
        if not layout.points[name] then return false, "Не задана точка: " .. name end
        local ok, reason = M.ValidatePosition(layout.points[name])
        if not ok then return false, name .. ": " .. reason end
    end
    for _, specification in ipairs({ { "cargo", config.objective_cargo, config.cargo_count or 1 },
        { "generators", config.objective_generators, config.generator_count or 1 } }) do
        if specification[2] then
            local entries = layout[specification[1]]
            if #entries < specification[3] then return false, "Недостаточно позиций: " .. specification[1] end
            for index = 1, specification[3] do
                local ok, reason = M.ValidatePosition(entries[index].pos)
                if not ok then return false, specification[1] .. " " .. index .. ": " .. reason end
            end
        end
    end
    return true
end

function M.PrepareRound(config)
    if config.placement_mode == "auto" then
        local ok, reason = generate(config)
        if not ok then return false, reason end
    end
    return M.Validate(config)
end
function M.CleanupRound() end -- objectives own the runtime entities, layout survives

local function editable(ply)
    if not IsValid(ply) or not ply:IsAdmin() then return false end
    local state = RQ.Game and RQ.Game.GetState()
    return not state or state.phase == "preparation" or state.phase == "waiting" or state.phase == "ended"
end
local function notice(ply, text)
    if IsValid(ply) then ply:ChatPrint("[Run Quest] " .. text) else print("[Run Quest] " .. text) end
end
local function nameValid(name)
    return type(name) == "string" and #name >= 1 and #name <= 48 and string.match(name, "^[%w_-]+$")
end
local function validateLoaded(input)
    if type(input) ~= "table" or input.schemaVersion ~= 1 or input.map ~= game.GetMap() or
        type(input.points) ~= "table" then return nil, "Неверная схема или карта сохранения" end
    local clean = makeLayout()
    for name in pairs(POINTS) do
        if input.points[name] then
            clean.points[name] = position(input.points[name])
            if not clean.points[name] then return nil, "Неверная позиция: " .. name end
        end
    end
    for _, kind in ipairs({ "cargo", "generators", "world" }) do
        if type(input[kind]) ~= "table" or #input[kind] > 128 then return nil, "Неверный список: " .. kind end
        for _, item in ipairs(input[kind]) do
            if type(item) ~= "table" or not position(item.pos) then return nil, "Неверная цель: " .. kind end
            local angle = item.ang or {}
            local yaw = tonumber(angle.y) or 0
            if not finite(yaw) then return nil, "Неверный угол цели" end
            local class
            if item.class ~= nil then
                if type(item.class) ~= "string" or #item.class > 100 or not item.class:match("^[%w_]+$") then
                    return nil, "Неверный класс предмета"
                end
                class = item.class
            end
            clean[kind][#clean[kind] + 1] = { pos = position(item.pos), ang = { p = 0, y = yaw, r = 0 }, class = class }
        end
    end
    return clean
end

concommand.Add("rq_point", function(ply, _, args)
    if not editable(ply) then return end
    local name = args[1]
    if not POINTS[name] then notice(ply, "Точки: evacuation, dropoff, sf_spawn, runner_spawn, monster_spawn, safe_zone") return end
    local ok, reason = M.ValidatePosition(ply:GetPos())
    if not ok then notice(ply, reason) return end
    M.GetLayout().points[name] = position(ply:GetPos())
    notice(ply, "Установлена точка " .. name)
end)
local function place(ply, _, args)
    if not editable(ply) then return end
    local kind = args[1] == "generator" and "generators" or args[1] == "cargo" and "cargo" or args[1] == "world" and "world" or nil
    if not kind then notice(ply, "rq_place cargo|generator|world [class]") return end
    local class = kind == "world" and args[2] or nil
    if class and (#class > 100 or not class:match("^[%w_]+$")) then notice(ply, "Неверный класс") return end
    local ok, reason = M.ValidatePosition(ply:GetPos())
    if not ok then notice(ply, reason) return end
    local entries = M.GetLayout()[kind]
    if #entries >= 128 then notice(ply, "Лимит: 128 позиций") return end
    entries[#entries + 1] = { pos = position(ply:GetPos()), ang = { p = 0, y = ply:EyeAngles().y, r = 0 }, class = class }
    notice(ply, "Добавлена позиция " .. kind .. " #" .. #entries)
end
concommand.Add("rq_objective_point", place)
concommand.Add("rq_place", place)
concommand.Add("rq_objective_points_clear", function(ply, _, args)
    if not editable(ply) then return end
    local kind = args[1] == "generator" and "generators" or args[1] == "cargo" and "cargo" or args[1] == "world" and "world" or nil
    if not kind then notice(ply, "rq_objective_points_clear cargo|generator|world") return end
    M.GetLayout()[kind] = {}
    notice(ply, "Очищены позиции " .. kind)
end)
concommand.Add("rq_layout_save", function(ply, _, args)
    if not editable(ply) then return end
    local name = args[1] or "default"
    if not nameValid(name) then notice(ply, "Имя: 1–48 букв / цифр / _ / -") return end
    local folder = "run_quest/layouts/" .. game.GetMap()
    file.CreateDir(folder)
    file.Write(folder .. "/" .. name .. ".json", util.TableToJSON(M.GetLayout(), true))
    notice(ply, "Расстановка сохранена: " .. name)
end)
concommand.Add("rq_layout_load", function(ply, _, args)
    if not editable(ply) then return end
    local name = args[1] or "default"
    if not nameValid(name) then notice(ply, "Неверное имя расстановки") return end
    local raw = file.Read("run_quest/layouts/" .. game.GetMap() .. "/" .. name .. ".json", "DATA")
    if not raw or #raw > 262144 then notice(ply, "Сохранение не найдено или слишком велико") return end
    local clean, reason = validateLoaded(util.JSONToTable(raw))
    if not clean then notice(ply, reason) return end
    M.layout = clean
    notice(ply, "Расстановка загружена: " .. name .. "; геометрия проверяется при включении")
end)
