-- R0-LIGHT isolated probe. This is not a production Run Quest module.
-- Stock gm_construct only. No screenspace filters or per-frame lightmap refresh.
if SERVER then AddCSLuaFile() end

local PREFIX = "[RQ LIGHT] "
local MESSAGE = "rq_light_probe_refresh"
local READY = "rq_light_probe_ready"
local SKY_FIELDS = {
    "TopColor", "BottomColor", "DuskIntensity", "SunSize", "DrawStars",
    "StarTexture", "StarLayers", "StarScale", "StarFade", "HDRScale"
}

if CLIENT then
    local generation = 0
    local function refresh(label)
        generation = generation + 1
        local expected = generation
        -- Engine lightstyle state replication and the net message are different
        -- channels. Two delayed rebuilds also make their ordering testable.
        for index, delay in ipairs({ 0.25, 1 }) do
            timer.Create("rq_light_probe_refresh_" .. index, delay, 1, function()
                if expected ~= generation then return end
                local started = SysTime()
                render.RedownloadAllLightmaps(true, true)
                print(PREFIX .. label .. " rebuild=" .. index .. " elapsed=" ..
                    string.format("%.3f", SysTime() - started) .. "s")
            end)
        end
    end

    net.Receive(MESSAGE, function()
        local revision = net.ReadUInt(32)
        local mode = net.ReadString()
        local scope = net.ReadString()
        local pattern = net.ReadString()
        refresh("revision=" .. revision .. " mode=" .. mode .. " scope=" .. scope ..
            " pattern=" .. pattern)
    end)

    hook.Add("InitPostEntity", "rq_light_probe_ready", function()
        if game.GetMap() ~= "gm_construct" then return end
        net.Start(READY)
        net.SendToServer()
    end)

    concommand.Add("rq_light_probe_refresh", function()
        if game.GetMap() ~= "gm_construct" then return end
        refresh("manual")
    end)
    return
end

util.AddNetworkString(MESSAGE)
util.AddNetworkString(READY)

-- Keep the baseline across Lua auto-refresh of this probe.
RQ_LIGHT_PROBE = RQ_LIGHT_PROBE or {
    revision = 0, mode = "day", scope = "sun", pattern = "m"
}
local state = RQ_LIGHT_PROBE

local function report(player, text)
    print(PREFIX .. text)
    if IsValid(player) then player:PrintMessage(HUD_PRINTCONSOLE, PREFIX .. text) end
end

local function allowed(player)
    return not IsValid(player) or player:IsAdmin() or game.SinglePlayer()
end

local function sendRefresh(recipient)
    net.Start(MESSAGE)
    net.WriteUInt(state.revision, 32)
    net.WriteString(state.mode)
    net.WriteString(state.scope)
    net.WriteString(state.pattern)
    if IsValid(recipient) then net.Send(recipient) else net.Broadcast() end
end

local function readBaseline()
    if state.baseline then return state.baseline end
    if game.GetMap() ~= "gm_construct" then return nil, "Only gm_construct is supported" end
    local sunLight
    for _, entity in ipairs(ents.FindByName("sun_light")) do
        if entity:GetClass() == "light_environment" then sunLight = entity break end
    end
    local sky = ents.FindByClass("env_skypaint")[1]
    if not IsValid(sunLight) or not IsValid(sky) then
        return nil, "Expected sun_light light_environment and env_skypaint were not found"
    end
    local style = tonumber(sunLight:GetInternalVariable("m_iStyle")) or
        tonumber(sunLight:GetKeyValues().style)
    if style ~= 33 then return nil, "Expected sun_light style 33; actual=" .. tostring(style) end

    local baseline = { sunLight = sunLight, sky = sky, skyValues = {}, suns = {}, fogs = {} }
    for _, name in ipairs(SKY_FIELDS) do
        baseline.skyValues[name] = sky["Get" .. name](sky)
    end
    for _, entity in ipairs(ents.FindByClass("env_sun")) do
        local enabled = entity:GetInternalVariable("m_bOn")
        baseline.suns[#baseline.suns + 1] = { entity = entity, enabled = enabled ~= false }
    end
    for _, entity in ipairs(ents.FindByClass("env_fog_controller")) do
        local values = entity:GetKeyValues()
        baseline.fogs[#baseline.fogs + 1] = {
            entity = entity,
            primary = tostring(values.fogcolor or "142 164 178"),
            secondary = tostring(values.fogcolor2 or "142 164 178")
        }
    end
    local pattern = sunLight:GetInternalVariable("m_iszPattern")
    baseline.sunPattern = type(pattern) == "string" and pattern ~= "" and pattern or "m"
    -- There is no public lightstyle getter. Style 0's baseline is explicitly
    -- the stock map default m; other lighting addons/editors are not supported.
    state.baseline = baseline
    return baseline
end

local function restoreBaseline(baseline)
    engine.LightStyle(0, "m")
    if IsValid(baseline.sunLight) then
        baseline.sunLight:Fire("SetPattern", baseline.sunPattern, 0)
        engine.LightStyle(33, baseline.sunPattern)
    end
    if IsValid(baseline.sky) then
        for _, name in ipairs(SKY_FIELDS) do
            baseline.sky["Set" .. name](baseline.sky, baseline.skyValues[name])
        end
    end
    for _, saved in ipairs(baseline.suns) do
        if IsValid(saved.entity) then
            saved.entity:Fire(saved.enabled and "TurnOn" or "TurnOff", "", 0)
        end
    end
    for _, saved in ipairs(baseline.fogs) do
        if IsValid(saved.entity) then
            saved.entity:Fire("SetColor", saved.primary, 0)
            saved.entity:Fire("SetColorSecondary", saved.secondary, 0)
        end
    end
end

local function apply(mode, scope, pattern)
    local baseline, reason = readBaseline()
    if not baseline then return false, reason end
    restoreBaseline(baseline)
    if mode == "night" then
        if scope == "sun" then
            baseline.sunLight:Fire("SetPattern", pattern, 0)
            engine.LightStyle(33, pattern)
        else
            -- Comparison: dim both stock artificial light and sunlight.
            baseline.sunLight:Fire("SetPattern", pattern, 0)
            engine.LightStyle(33, pattern)
            engine.LightStyle(0, pattern)
        end
        local sky = baseline.sky
        sky:SetTopColor(Vector(0.005, 0.009, 0.025))
        sky:SetBottomColor(Vector(0.015, 0.020, 0.040))
        sky:SetDuskIntensity(0)
        sky:SetSunSize(0)
        sky:SetDrawStars(true)
        sky:SetStarTexture("skybox/starfield")
        sky:SetStarLayers(1)
        sky:SetStarScale(0.5)
        sky:SetStarFade(1.5)
        sky:SetHDRScale(0.56)
        for _, saved in ipairs(baseline.suns) do
            if IsValid(saved.entity) then saved.entity:Fire("TurnOff", "", 0) end
        end
        for _, saved in ipairs(baseline.fogs) do
            if IsValid(saved.entity) then
                saved.entity:Fire("SetColor", "12 18 30", 0)
                saved.entity:Fire("SetColorSecondary", "12 18 30", 0)
            end
        end
    end
    state.mode, state.scope, state.pattern = mode, scope, pattern
    state.revision = state.revision + 1
    -- Fire uses the entity I/O queue. Wait before requesting client rebuilds.
    timer.Create("rq_light_probe_publish", 0.1, 1, function() sendRefresh() end)
    return true
end

concommand.Add("rq_light_probe", function(player, _, args)
    if not allowed(player) then return end
    local mode, scope, pattern = args[1], args[2] or "sun", args[3] or "b"
    if mode == "restore" or mode == "day" then mode, scope, pattern = "day", "sun", "m" end
    if (mode ~= "day" and mode ~= "night") or (scope ~= "sun" and scope ~= "global") or
        not string.match(pattern, "^[b-m]$") then
        report(player, "Usage: rq_light_probe day|restore|night [sun|global] [b-m]")
        return
    end
    local ok, reason = apply(mode, scope, pattern)
    report(player, ok and ("Applied " .. mode .. " scope=" .. scope .. " pattern=" .. pattern ..
        " revision=" .. state.revision) or ("Rejected: " .. tostring(reason)))
end)

concommand.Add("rq_light_probe_status", function(player)
    if not allowed(player) then return end
    report(player, "map=" .. game.GetMap() .. " mode=" .. state.mode .. " scope=" .. state.scope ..
        " pattern=" .. state.pattern .. " revision=" .. state.revision ..
        " baseline=" .. tostring(state.baseline ~= nil))
end)

net.Receive(READY, function(_, player)
    if game.GetMap() ~= "gm_construct" or not IsValid(player) then return end
    if player.RQLightProbeReady and player.RQLightProbeReady > CurTime() then return end
    player.RQLightProbeReady = CurTime() + 2
    timer.Simple(0.25, function()
        if IsValid(player) then sendRefresh(player) end
    end)
end)

hook.Add("PostCleanupMap", "rq_light_probe_cleanup", function()
    if game.GetMap() ~= "gm_construct" or not state.baseline then return end
    local mode, scope, pattern = state.mode, state.scope, state.pattern
    state.baseline = nil -- map entities were recreated; capture their new defaults
    timer.Simple(0, function()
        local ok, reason = apply(mode, scope, pattern)
        if not ok then print(PREFIX .. "PostCleanupMap failed: " .. tostring(reason)) end
    end)
end)
