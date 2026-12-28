local RQ = RunQuest
local Monsters = RQ.Monsters
local active
local serial = 0
local cleaning = false
local combatPhases = { active = true, extraction = true, withdrawal = true }

local function safeCall(object, name, ...)
    if not object or type(object[name]) ~= "function" then return false end
    return pcall(object[name], object, ...)
end

local function warning(session, code, message, offer)
    if session.warningCodes[code] then return end
    session.warningCodes[code] = true
    session.warnings[#session.warnings + 1] = { code = code, message = message }
    if offer then session.offerInvulnerability = true end
    if PrintMessage then PrintMessage(HUD_PRINTTALK, "[Run Quest] " .. message) end
    hook.Run("RunQuestMonsterNotice", code, message)
end

local function current(session)
    return active == session and not cleaning
end

local function isImmune(session)
    if session.explicitImmune ~= nil then return session.explicitImmune end
    return session.config.monster_weapon_mode == "immune"
end

local function participant(ply)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return nil end
    if not RQ.Game or not RQ.Game.GetPlayer then return nil end
    if RQ.Game.IsTransitioning and RQ.Game.IsTransitioning(ply) then return nil end
    local record = RQ.Game.GetPlayer(ply)
    if not record or record.alive == false then return nil end
    if record.role ~= "runner" and record.role ~= "special_forces" then return nil end
    return record
end

local function inRound()
    local state = RQ.Game and RQ.Game.GetState and RQ.Game.GetState()
    return state and combatPhases[state.phase] == true
end

local function normalizedHit(session, target)
    if not current(session) or not session.ready or not inRound() then return false end
    if CurTime() < (session.nextHit or 0) or CurTime() < (session.stunUntil or 0) then return false end
    local record = participant(target)
    if not record then return false end
    session.nextHit = CurTime() + 2 -- Prototype: Adam's default primary-hit cooldown.
    if record.role == "runner" then
        if not RQ.Game.ApplyRunnerHit then
            warning(session, "missing_hit_handler", "Runner hit handler is unavailable; Adam attacks are paused.")
            return false
        end
        RQ.Game.ApplyRunnerHit(target, session.entity, 1)
    else
        -- Prototype assumption: Adam retains lethal conventional damage against SF.
        local damage = DamageInfo()
        damage:SetDamage(math.max(target:Health(), 1) + 100)
        damage:SetDamageType(DMG_GENERIC)
        damage:SetAttacker(session.entity)
        damage:SetInflictor(session.entity)
        session.delivering = true
        local ok, err = pcall(target.TakeDamageInfo, target, damage)
        session.delivering = false
        if not ok then warning(session, "sf_damage_failed", tostring(err)) end
    end
    return true
end

local function playerAttack(session, ply, costume)
    if not current(session) or ply ~= session.entity or not IsValid(costume) then return end
    if ply.EA_Locked or ply.EA_Invis or ply.EA_PortalTok or ply.lobbyFreeze then return end
    local puppet = costume.GetPuppet and costume:GetPuppet()
    local trace = util.TraceHull({ start = ply:EyePos(), endpos = ply:EyePos() + ply:GetAimVector() * 115,
        mins = Vector(-18, -18, -18), maxs = Vector(18, 18, 18),
        filter = { ply, costume, puppet }, mask = MASK_SHOT })
    normalizedHit(session, trace.Entity)
end

local function register(entity)
    if IsValid(entity) and RQ.Game and RQ.Game.RegisterMonsterEntity then RQ.Game.RegisterMonsterEntity(entity) end
end

local function suppressScare(session)
    local cvar = GetConVar and GetConVar("entitya_scare_damage")
    if not cvar or not cvar.SetFloat then
        warning(session, "scare_not_suppressed", "Adam scare damage could not be disabled; runner-hit compatibility is incomplete.")
        return
    end
    local ok = pcall(function()
        session.scareCvar, session.scareOriginal = cvar, cvar:GetString()
        cvar:SetFloat(0)
        assert(cvar:GetFloat() == 0)
    end)
    if ok then
        warning(session, "scare_suppressed", "Adam scare health damage is disabled during this round; invisibility remains available.")
    else
        warning(session, "scare_not_suppressed", "Adam scare damage override failed; runner-hit compatibility is incomplete.")
    end
end

local function applyHealth(session)
    if session.healthAttempted then return end
    session.healthAttempted = true
    local entity, hp = session.entity, tonumber(session.config.monster_health)
    if not hp or hp <= 0 or hp ~= hp or hp == math.huge then
        warning(session, "health_unsupported", "Monster health is invalid. The round may continue; the host can choose invulnerability.", true)
        return
    end
    hp = math.floor(hp)
    local ok = pcall(function()
        entity:SetMaxHealth(hp)
        entity:SetHealth(hp)
        assert(entity:Health() == hp and entity:GetMaxHealth() == hp)
    end)
    session.healthApplied = ok
    if not ok then
        warning(session, "health_unsupported", "Не удалось задать здоровье монстра. Можно включить неуязвимость.", true)
    end
    if session.control == "player" then
        if isImmune(session) then safeCall(entity, "GodEnable") else safeCall(entity, "GodDisable") end
    end
end

local function prepare(session)
    if not current(session) or session.deathReported then return end
    local entity = session.entity
    if not IsValid(entity) then
        warning(session, "spawn_failed", "Монстр исчез во время загрузки.")
        return
    end
    if session.control == "player" then
        local costume = session.costume
        local mapped = pk_pills and pk_pills.getMappedEnt and pk_pills.getMappedEnt(entity)
        local puppet = IsValid(costume) and costume.GetPuppet and costume:GetPuppet()
        if not IsValid(costume) or mapped ~= costume or not costume.formTable or not IsValid(puppet) then
            if CurTime() < session.readyDeadline then timer.Simple(0.05, function() prepare(session) end) return end
            warning(session, "not_ready", "Превращение не завершилось. Проверьте аддон монстра.", true)
            return
        end
        if costume:GetPillForm() ~= session.provider.pill or costume:GetPillUser() ~= entity then
            warning(session, "wrong_form", "Аддон применил другое превращение.")
            return
        end
        if session.adam then
            -- Only Adam needs a replacement for its scripted execution.
            costume.formTable = table.Copy(costume.formTable)
            costume.formTable.attack = { mode = "trigger", func = function(ply, ent) playerAttack(session, ply, ent) end }
            suppressScare(session)
        end
        costume.locked = true -- In-memory round lock; no base lock files are changed.
        register(costume)
        register(puppet)
    elseif session.adam then
        if entity.EA_Removing then warning(session, "spawn_failed", "Adam rejected this NextBot instance.") return end
        local oldTarget = entity.ValidTarget
        entity.ValidTarget = function(self, target)
            return current(session) and participant(target) ~= nil and (not oldTarget or oldTarget(self, target))
        end
        entity.KillTarget = function(_, target) return normalizedHit(session, target) end
        if entity.HasNav and not entity:HasNav() then warning(session, "missing_navmesh", "This map has no loaded navmesh; Adam movement is not reliable.") end
    elseif entity.IsNPC and entity:IsNPC() and entity.AddRelationship then
        -- Some selectable NPCs default to friendly. Change only this instance.
        if not safeCall(entity, "AddRelationship", "player D_HT 99") then
            warning(session, "npc_relationship", "Аддон не позволил настроить враждебность NPC к игрокам.")
        end
    end
    session.ready = true
    register(entity)
    applyHealth(session)
    if not session.adam then
        warning(session, "addon_compatibility", "У выбранного монстра свои способности. Аддон может обходить настройки ударов и урона.", true)
    end
    hook.Run("RunQuestMonsterReady", entity, session.healthApplied == true)
end

function Monsters.GetEntity()
    return active and not active.deathReported and IsValid(active.entity) and active.entity or nil
end

function Monsters.GetStatus()
    local session = active
    if not session then return { active = false, ready = false, runtimeVerified = false } end
    local entity = session.entity
    return { active = IsValid(entity) and not session.deathReported, provider = session.provider.id, control = session.control, ready = session.ready == true,
        healthApplied = session.healthApplied == true, health = IsValid(entity) and entity:Health() or nil,
        maxHealth = IsValid(entity) and entity:GetMaxHealth() or nil, invulnerable = isImmune(session),
        offerInvulnerability = session.offerInvulnerability == true, warnings = table.Copy(session.warnings),
        runtimeVerified = false, primaryAttack = session.adam and "normalized_strike" or "addon", stunDuration = 1.5 }
end

function Monsters.SetInvulnerable(value)
    if not active or not IsValid(active.entity) then return false, "no_monster" end
    active.explicitImmune = value == true
    if active.control == "player" then
        local ok = safeCall(active.entity, value and "GodEnable" or "GodDisable")
        if not ok then warning(active, "invulnerability_failed", "Не удалось изменить неуязвимость монстра.", true) return false, "invulnerability_failed" end
    end
    return true
end

local function clearAdamAbilities(ply)
    -- Invalidate only this Adam's old ability callbacks, then release any owned victim.
    ply.EA_AnimTok = (ply.EA_AnimTok or 0) + 1
    ply.EA_AnimTok0 = (ply.EA_AnimTok0 or 0) + 1
    ply.EA_StunTok = (ply.EA_StunTok or 0) + 1
    ply.EA_PortalTok = nil
    if EA_CancelAbilities then pcall(EA_CancelAbilities, ply) end
    if EA_EndStunAnim then pcall(EA_EndStunAnim, ply) end
    timer.Remove("EA_CATStun" .. ply:EntIndex())
    for _, victim in ipairs(player.GetAll()) do
        if victim.EA_KilledBy == ply and (victim.EA_KillLock or 0) > CurTime() then
            victim:Freeze(false)
            victim.EA_KillLock, victim.EA_KilledBy, victim.EA_EndPose = nil, nil, nil
        end
    end
    ply.EA_Locked, ply.EA_StunOwn, ply.EA_Busy, ply.EA_Cast, ply.EA_PortalMode = nil, nil, nil, nil, nil
    for _, key in ipairs({ "EA_KillStart", "EA_KillDur", "EA_StunUntil", "EA_NoRunUntil", "EA_NoJump" }) do ply:SetNWFloat(key, 0) end
    for _, key in ipairs({ "EA_PortalCast", "EA_PortalMode", "EA_Invis" }) do ply:SetNWBool(key, false) end
end

local function clearPlayer(session)
    local ply = session.entity
    if not IsValid(ply) then return end
    if session.adam then clearAdamAbilities(ply) end
    if IsValid(session.costume) then
        if pk_pills and pk_pills.getMappedEnt and pk_pills.getMappedEnt(ply)==session.costume and pk_pills.unmapEnt then
            pk_pills.unmapEnt(ply,session.costume)
        end
        -- Same removal path as restore, without preserve drops or persistent-lock writes.
        session.costume.notDead = true
        session.costume:Remove()
    end
    if session.originalMax then ply:SetMaxHealth(session.originalMax) end
    if session.originalHealth then ply:SetHealth(math.min(session.originalHealth,ply:GetMaxHealth())) end
    if session.originalModel then ply:SetModel(session.originalModel) end
    if session.originalGod then safeCall(ply, "GodEnable") else safeCall(ply, "GodDisable") end
    ply:Freeze(session.originalFrozen == true)
end

function Monsters.Cleanup()
    local session = active
    active = nil
    if not session then return end
    cleaning = true
    timer.Remove("RunQuest.MonsterStun." .. session.id)
    if session.scareCvar then
        pcall(function()
            -- Preserve a host/addon change made after our override.
            if session.scareCvar:GetFloat() == 0 then session.scareCvar:SetString(session.scareOriginal) end
        end)
    end
    if session.adam and EA_PORTALS then
        local changed = false
        for index = #EA_PORTALS, 1, -1 do
            if EA_PORTALS[index].owner == session.entity then table.remove(EA_PORTALS, index) changed = true end
        end
        if changed and EA_PortalSync then pcall(EA_PortalSync) end
    end
    local ok, err = pcall(function()
        if session.control == "player" then clearPlayer(session)
        elseif IsValid(session.entity) then
            local victim = session.adam and session.entity.EA_KillTgt
            if IsValid(victim) and victim:IsPlayer() then victim:Freeze(false) end
            session.entity:Remove()
        end
    end)
    cleaning = false
    if not ok then
        if ErrorNoHalt then ErrorNoHalt("[Run Quest] Monster cleanup: " .. tostring(err) .. "\n") end
        return false, "cleanup_failed"
    end
    return true
end

-- Spawnmenu variants can share one entity class. Use the server's definition
-- for the selected variant, never model, flags or equipment sent by a client.
local function spawnAI(entity, pos, host, npc)
    entity:SetPos(pos)
    if IsValid(host) then entity:SetCreator(host) end
    local model
    if npc then
        model = npc.Model
        if type(model) == "table" then model = #model > 0 and model[math.random(#model)] or nil end
        if model then entity:SetModel(model) end
        if npc.Material then entity:SetMaterial(npc.Material) end
        if npc.Skin then entity:SetSkin(npc.Skin) end
        local flags = npc.TotalSpawnFlags or bit.bor(SF_NPC_FADE_CORPSE, SF_NPC_ALWAYSTHINK, npc.SpawnFlags or 0)
        entity:SetKeyValue("spawnflags", flags)
        entity.SpawnFlags = flags
        local weapon = type(npc.Weapons) == "table" and npc.Weapons[1]
        if type(weapon) == "string" and weapon ~= "none" then
            entity:SetKeyValue("additionalequipment", weapon)
        end
        for key, value in pairs(npc.KeyValues or {}) do entity:SetKeyValue(key, value) end
        if type(npc.OnFloor) == "function" then npc.OnFloor(entity) end
    end
    entity:Spawn()
    entity:Activate()
    if not npc or not IsValid(entity) then return end
    if model and entity:GetModel() ~= model then entity:SetModel(model) end
    if npc.Skin then entity:SetSkin(npc.Skin) end
    for group, value in pairs(npc.BodyGroups or {}) do entity:SetBodygroup(group, value) end
end

function Monsters.Start(config, monsterPlayer)
    config = config or {}
    local control = config.monster_control or "player"
    local provider, reason = Monsters.Resolve(config.monster_provider or "adam", control)
    if not provider then return false, reason end
    Monsters.Cleanup()
    serial = serial + 1
    local session = { id = serial, config = table.Copy(config), control = control, provider = provider, adam = provider.id == "adam",
        warnings = {}, warningCodes = {}, readyDeadline = CurTime() + 2 }
    if session.control == "player" then
        if not IsValid(monsterPlayer) or not monsterPlayer:IsPlayer() or not monsterPlayer:Alive() then return false, "invalid_monster_player" end
        session.entity = monsterPlayer
        session.originalMax = monsterPlayer:GetMaxHealth()
        session.originalHealth = monsterPlayer:Health()
        session.originalModel = monsterPlayer:GetModel()
        session.originalGod = monsterPlayer.HasGodMode and monsterPlayer:HasGodMode() or false
        session.originalFrozen = monsterPlayer.IsFrozen and monsterPlayer:IsFrozen() or false
        active = session
        local previous = pk_pills.getMappedEnt(monsterPlayer)
        local ok, costume = pcall(pk_pills.apply, monsterPlayer, provider.pill)
        if not ok or not IsValid(costume) then
            local mapped = pk_pills.getMappedEnt(monsterPlayer)
            if mapped ~= previous then session.costume = mapped end
            Monsters.Cleanup()
            if not ok and RQ.Game.RecordError then RQ.Game.RecordError("monster_pill",costume) end
            return false, "Не удалось применить превращение «" .. provider.name .. "»."
        end
        session.costume = costume
    elseif session.control == "ai" then
        local npc
        if provider.npcKey then
            npc = list.Get("NPC")[provider.npcKey]
            if not npc or npc.Class ~= provider.nextbot then return false, "Выбранный NPC недоступен на сервере." end
        end
        local pos = RQ.Map and RQ.Map.GetPoint and RQ.Map.GetPoint("monster_spawn")
        local host = player.GetAll()[1]
        if not pos and IsValid(host) then pos = host:GetPos() + Vector(100, 0, 0) end
        if not pos then return false, "missing_monster_position" end
        local ok, entity = pcall(ents.Create, provider.nextbot)
        if not ok or not IsValid(entity) then return false, "Не удалось создать монстра «" .. provider.name .. "»." end
        session.entity = entity
        active = session
        local spawned, err = pcall(spawnAI, entity, pos, host, npc)
        if not spawned or not IsValid(entity) then
            Monsters.Cleanup()
            if not spawned and RQ.Game.RecordError then RQ.Game.RecordError("monster_spawn",err) end
            return false, "Не удалось загрузить монстра «" .. provider.name .. "»."
        end
    else
        return false, "invalid_monster_control"
    end
    -- NextBot Initialize schedules its one-Adam check at delay zero before this callback.
    timer.Simple(0, function() prepare(session) end)
    return true
end

function Monsters.Respawn(config, monsterPlayer)
    return Monsters.Start(config, monsterPlayer)
end

local function stun(session)
    session.stunUntil = CurTime() + 1.5 -- Explicit prototype duration, exposed by GetStatus.
    local entity = session.entity
    if session.control == "player" then
        if session.adam then entity.EA_Locked = true end
        if session.wasFrozen == nil then session.wasFrozen = entity:IsFrozen() end
        entity:Freeze(true)
    elseif session.adam then
        entity.EA_StunUntil = math.max(entity.EA_StunUntil or 0, session.stunUntil)
    elseif entity:IsNPC() and SCHED_NPC_FREEZE and entity.SetSchedule then
        entity:SetSchedule(SCHED_NPC_FREEZE)
    elseif entity.loco and entity.loco.GetDesiredSpeed and entity.loco.SetDesiredSpeed then
        session.savedSpeed = session.savedSpeed or entity.loco:GetDesiredSpeed()
        entity.loco:SetDesiredSpeed(0)
    else
        warning(session, "stun_unsupported", "Аддон монстра не поддерживает стандартное оглушение.", true)
    end
    timer.Create("RunQuest.MonsterStun." .. session.id, 1.5, 1, function()
        if not current(session) or not IsValid(entity) or session.deathReported then return end
        if session.control == "player" then
            if session.adam then entity.EA_Locked = nil end
            entity:Freeze(session.wasFrozen == true)
            session.wasFrozen = nil
        elseif session.savedSpeed and entity.loco then
            if entity.loco:GetDesiredSpeed() == 0 then entity.loco:SetDesiredSpeed(session.savedSpeed) end
            session.savedSpeed = nil
        elseif not session.adam and SCHED_NPC_FREEZE and entity.IsCurrentSchedule and entity:IsCurrentSchedule(SCHED_NPC_FREEZE) then
            entity:ClearSchedule()
        end
    end)
end

hook.Add("EntityTakeDamage", "RunQuest.MonsterPolicy", function(target, damage)
    local session = active
    if not session or cleaning or not session.ready then return end
    if target == session.entity then
        if isImmune(session) then damage:SetDamage(0) return true end
        if session.config.monster_weapon_mode == "stun" then
            damage:SetDamage(0)
            stun(session)
            return true
        end
        return
    end
    -- Other providers retain their own attacks. The core normalizes direct
    -- damage to runners using the registered monster, costume and puppet.
    if not session.adam then return end
    local attacker = damage:GetAttacker()
    local owned = attacker == session.entity or attacker == session.costume
    if not owned and RQ.Game and RQ.Game.IsMonsterEntity then owned = RQ.Game.IsMonsterEntity(attacker) end
    if owned and not session.delivering and participant(target) then
        damage:SetDamage(0)
        normalizedHit(session, target)
        return true
    end
end)

local function reportAIDeath(session)
    if not current(session) or session.deathReported or not inRound() then return end
    session.deathReported, session.ready = true, false
    if RQ.Game and RQ.Game.MonsterDied then RQ.Game.MonsterDied() end
end

hook.Add("OnNPCKilled", "RunQuest.MonsterDied", function(entity)
    if active and active.control == "ai" and entity == active.entity then reportAIDeath(active) end
end)

-- Some scripted NextBots remove themselves without firing OnNPCKilled.
hook.Add("EntityRemoved", "RunQuest.MonsterRemoved", function(entity)
    local session = active
    if not session or not session.ready or session.control ~= "ai" or entity ~= session.entity then return end
    timer.Simple(0, function() reportAIDeath(session) end)
end)

hook.Add("FH_PlayerShouldJumpscare", "RunQuest.MonsterNoLegacyCapture", function(attacker)
    if active and active.adam and active.control == "player" and attacker == active.entity then return false end
end)

hook.Add("Think", "RunQuest.MonsterReadiness", function()
    local session = active
    if not session or cleaning or not session.ready then return end
    if session.control == "player" and IsValid(session.entity) and session.entity:Alive() and
        (not IsValid(session.costume) or not pk_pills or not pk_pills.getMappedEnt or pk_pills.getMappedEnt(session.entity) ~= session.costume) then
        session.ready = false
        warning(session, "transformation_lost", "Аддон снял превращение во время раунда.")
    end
end)
