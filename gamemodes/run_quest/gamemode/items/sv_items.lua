local RQ = RunQuest
local Items = RQ.Items
local worldSession
local serial = 0

local function position(value)
    if isvector and isvector(value) then return value end
    if type(value) ~= "table" or not tonumber(value.x) or not tonumber(value.y) or not tonumber(value.z) then return nil end
    return Vector(tonumber(value.x), tonumber(value.y), tonumber(value.z))
end

local function angles(value)
    if isangle and isangle(value) then return value end
    value = type(value) == "table" and value or {}
    return Angle(tonumber(value.p) or 0, tonumber(value.y) or 0, tonumber(value.r) or 0)
end

function Items.GiveLoadout(ply, role, config)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return false, "invalid_player" end
    config = config or {}
    local loadout = role == "special_forces" and config.sf_loadout or config.runner_loadout
    if role ~= "runner" and role ~= "special_forces" then return true end
    local failures = {}
    ply:StripWeapons()
    ply:StripAmmo()
    local function grant(class)
        if ply:HasWeapon(class) then return end
        local ok, weapon = pcall(ply.Give, ply, class)
        if ok and IsValid(weapon) then return weapon end
        failures[#failures + 1] = class .. ": give_failed"
    end
    for index, entry in ipairs(type(loadout) == "table" and loadout or {}) do
        if index > 64 then failures[#failures + 1] = "loadout_limit" break end
        local class = type(entry) == "table" and entry.class or entry
        if not Items.IsAvailable(class, true) then
            failures[#failures + 1] = tostring(class) .. ": unavailable_weapon"
        else
            local weapon = grant(class)
            if weapon and type(entry) == "table" and tonumber(entry.ammo) and weapon.GetPrimaryAmmoType then
                local ammoType = weapon:GetPrimaryAmmoType()
                if ammoType and ammoType >= 0 then
                    ply:GiveAmmo(math.max(0, math.min(10000, math.floor(tonumber(entry.ammo)))), ammoType, true)
                end
            end
        end
    end
    -- Built-in grants also apply to older presets without rewriting their custom lists.
    if config.fists_enabled ~= false then grant("weapon_fists") end
    if config.radar_enabled then grant("weapon_rq_radar") end
    return #failures == 0, table.concat(failures, "; ")
end

function Items.CleanupWorld()
    local session = worldSession
    worldSession = nil
    if not session then return end
    timer.Remove(session.timer)
    for _, slot in ipairs(session.slots) do
        if IsValid(slot.entity) then slot.entity:Remove() end
    end
end

function Items.SpawnWorld(config, layout)
    Items.CleanupWorld()
    config, layout = config or {}, layout or {}
    serial = serial + 1
    local session = { slots = {}, timer = "RunQuest.WorldItems." .. serial }
    worldSession = session
    local failures, nextPoint = {}, 0
    local points = type(layout.world) == "table" and layout.world or {}
    local function selectPoint(class)
        local suitable = {}
        for _, point in ipairs(points) do
            if not point.class or point.class == class then
                local pos = position(point.pos or point.position or point)
                if pos then suitable[#suitable + 1] = { pos = pos, ang = angles(point.ang or point.angles) } end
            end
        end
        if #suitable == 0 then return nil end
        nextPoint = nextPoint + 1
        local point = suitable[((nextPoint - 1) % #suitable) + 1]
        return { pos = point.pos + Vector(0, 0, math.floor((nextPoint - 1) / #suitable) * 12), ang = point.ang }
    end
    local function spawnSlot(slot)
        if worldSession ~= session then return end
        local ok, entity = pcall(ents.Create, slot.class)
        if not ok or not IsValid(entity) then return false end
        entity.RunQuestWorldItem = true
        entity:SetPos(slot.pos)
        entity:SetAngles(slot.ang)
        local spawned = pcall(function() entity:Spawn() entity:Activate() end)
        if not spawned or not IsValid(entity) then
            if IsValid(entity) then entity:Remove() end
            return false
        end
        slot.entity, slot.missingSince = entity, nil
        return true
    end
    for _, entry in ipairs(type(config.world_items) == "table" and config.world_items or {}) do
        if type(entry) == "table" and Items.IsAvailable(entry.class, false) then
            local count = math.max(0, math.min(100, math.floor(tonumber(entry.count) or 1)))
            for _ = 1, count do
                if #session.slots >= 500 then failures[#failures + 1] = "world_item_limit" break end
                local point = selectPoint(entry.class)
                if not point then failures[#failures + 1] = entry.class .. ": missing_world_positions" break end
                local slot = { class = entry.class, pos = point.pos, ang = point.ang,
                    respawn = math.max(0, tonumber(entry.respawn) or 0) }
                session.slots[#session.slots + 1] = slot
                if not spawnSlot(slot) then failures[#failures + 1] = entry.class .. ": spawn_failed" end
            end
        else
            failures[#failures + 1] = tostring(type(entry) == "table" and entry.class or entry) .. ": unavailable_item"
        end
    end
    if #session.slots > 0 then
        timer.Create(session.timer, 0.5, 0, function()
            if worldSession ~= session then timer.Remove(session.timer) return end
            for _, slot in ipairs(session.slots) do
                -- A picked-up weapon remains valid in a player's inventory.
                local taken = IsValid(slot.entity) and slot.entity.GetOwner and IsValid(slot.entity:GetOwner())
                if slot.respawn > 0 and (not IsValid(slot.entity) or taken) then
                    if taken then slot.entity = nil end
                    slot.missingSince = slot.missingSince or CurTime()
                    if CurTime() >= slot.missingSince + slot.respawn then spawnSlot(slot) end
                end
            end
        end)
    end
    return #failures == 0, table.concat(failures, "; ")
end
