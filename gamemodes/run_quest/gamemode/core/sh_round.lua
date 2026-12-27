RunQuest = RunQuest or {}
local Round = {}
Round.__index = Round
RunQuest.Round = Round

function Round.new(config, randomIndex)
    return setmetatable({config=config, randomIndex=randomIndex or math.random, players={}, events={},
        phase="preparation", enabled=false, roundId=0, now=0}, Round)
end
function Round:Emit(kind, fields)
    local e = fields or {}
    e.type, e.roundId = kind, self.roundId
    self.events[#self.events+1] = e
end
function Round:DrainEvents()
    local out = self.events
    self.events = {}
    return out
end
function Round:SetPhase(phase, reason)
    self.phase, self.reason = phase, reason
    self:Emit("phase_changed", {phase=phase, reason=reason})
end
function Round:IsRunning()
    return self.phase == "active" or self.phase == "extraction" or self.phase == "withdrawal"
end
function Round:SetRole(p, role, alive)
    p.role, p.alive = role, alive == true
    self:Emit("role_changed", {playerId=p.id, role=role, alive=p.alive})
end
function Round:AddPlayer(id, name, human)
    local old = self.players[id]
    if old and old.connected then return old end
    -- Rejoining cannot erase a result or a committed escape in the same round.
    local p = old or {id=id, result="pending", runnerEscaped=false, sfEscaped=false}
    p.name, p.connected, p.human, p.ready = name, true, human ~= false, false
    self.players[id] = p
    local sf = self:IsRunning() and self.config.death_mode == "special_forces" and not p.sfEscaped
    self:SetRole(p, sf and "special_forces" or "observer", sf)
    return p
end
function Round:Connected()
    local out = {}
    for _, p in pairs(self.players) do if p.connected and p.human then out[#out+1] = p end end
    table.sort(out, function(a,b) return a.id < b.id end)
    return out
end
function Round:Enable()
    if self:IsRunning() then return false end
    self.enabled, self.deadline = true, nil
    for _, p in pairs(self.players) do p.ready = false end
    self:SetPhase("waiting", "ready_required")
    return true
end
function Round:Ready(id, now)
    self.now = now or self.now
    local p = self.players[id]
    if not self.enabled or self.phase ~= "waiting" or not p or not p.connected then return false end
    p.ready = not p.ready
    return self:TryStart()
end
function Round:TryStart()
    local players = self:Connected()
    if self.phase ~= "waiting" or #players < 2 then return false end
    for _, p in ipairs(players) do if not p.ready then return false end end
    self.roundId = self.roundId + 1
    local monster = self.config.monster_control == "player" and players[self.randomIndex(#players)] or nil
    self.monsterId = monster and monster.id or nil
    self.deadline = (self.config.use_round_timer or self.config.death_mode == "respawn") and (self.now+self.config.round_duration) or nil
    self.objectivesComplete = false
    for _, p in pairs(self.players) do
        p.result, p.runnerEscaped, p.sfEscaped, p.initialRunner = "pending", false, false, false
        p.ready, p.respawnAt, p.hitsRemaining = false, nil, self.config.runner_hits
        if p.connected and p.human then
            p.initialRunner = p ~= monster
            self:SetRole(p, p == monster and "monster" or "runner", true)
        else self:SetRole(p, "observer", false) end
    end
    self:SetPhase("active", "all_ready")
    self:Emit("round_started", {monsterId=self.monsterId})
    return true
end
function Round:Finish(reason, monsterWins)
    if not self:IsRunning() then return false end
    for _, p in pairs(self.players) do
        if p.runnerEscaped or p.sfEscaped then p.result = "win"
        elseif p.role == "monster" then p.result = monsterWins and "win" or "lose"
        elseif reason == "monster_disconnected" or reason == "monster_killed" then
            p.result = (p.connected and (p.role == "runner" or p.role == "special_forces")) and "win" or "lose"
        elseif p.result ~= "win" then p.result = "lose" end
    end
    self:SetPhase("ended", reason)
    self:Emit("round_ended", {reason=reason, monsterWins=monsterWins})
    return true
end
function Round:RemovePlayer(id)
    local p = self.players[id]
    if not p then return end
    p.connected, p.ready, p.alive = false, false, false
    if self:IsRunning() and p.role == "monster" then self:Finish("monster_disconnected", false)
    elseif self:IsRunning() then self:CheckRunners() end
end
function Round:CheckRunners()
    if not self:IsRunning() then return end
    local remaining, escaped = 0, 0
    for _, p in pairs(self.players) do
        if p.runnerEscaped then escaped = escaped + 1 end
        if p.connected and p.role == "runner" and not p.runnerEscaped and
            (p.alive or p.respawnAt or self.config.death_mode == "rescue") then remaining = remaining + 1 end
    end
    if remaining > 0 then return end
    if self.config.death_mode == "special_forces" and escaped > 0 then
        if self.phase ~= "withdrawal" then
            self:SetPhase("withdrawal", "all_runners_resolved")
            self:Emit("notice", {message="Все спасённые учтены. Спецназ, отходите к эвакуации!"})
        end
        self:CheckWithdrawal()
    else self:Finish(escaped > 0 and "all_runners_resolved" or "no_runners", escaped == 0) end
end
function Round:CheckWithdrawal()
    if self.phase ~= "withdrawal" then return end
    for _, p in pairs(self.players) do
        if p.connected and p.role == "special_forces" and not p.sfEscaped then return end
    end
    self:Finish("special_forces_evacuated", false)
end
function Round:Die(id, now)
    local p = self.players[id]
    if not self:IsRunning() or not p or not p.alive then return false end
    self.now, p.alive = now or self.now, false
    if p.role == "monster" then
        if self.config.monster_death == "respawn" then p.respawnAt = self.now+self.config.monster_respawn_delay
        else self:Finish("monster_killed", false) end
    elseif p.role == "special_forces" then p.respawnAt = self.now+self.config.sf_respawn_delay
    elseif p.role == "runner" then
        if self.config.death_mode == "special_forces" then self:SetRole(p, "special_forces", false); p.respawnAt = self.now+self.config.sf_respawn_delay
        elseif self.config.death_mode == "respawn" then p.respawnAt = self.now+self.config.respawn_delay
        elseif self.config.death_mode == "spectate" then self:SetRole(p, "observer", false)
        elseif self.config.death_mode == "rescue" then self:Emit("notice", {playerId=id, message="Ожидайте спасения товарищем"}) end
        self:CheckRunners()
    end
    return true
end
function Round:Hit(id, now)
    local p = self.players[id]
    if not self:IsRunning() or not p or p.role ~= "runner" or not p.alive then return false end
    p.hitsRemaining = math.max(0, p.hitsRemaining-1)
    if p.hitsRemaining == 0 then self:Die(id, now); return true end
    return false
end
function Round:Rescue(id)
    local p = self.players[id]
    if not self:IsRunning() or self.config.death_mode ~= "rescue" or not p or p.role ~= "runner" or p.alive then return false end
    p.alive, p.hitsRemaining = true, self.config.runner_hits
    self:Emit("player_respawn", {playerId=id, role=p.role, rescued=true})
    return true
end
function Round:CompleteObjectives()
    if self.phase ~= "active" then return false end
    self.objectivesComplete = true
    if self.config.objective_finish == "instant_win" then
        for _, p in pairs(self.players) do
            if p.connected and p.role == "runner" and p.alive then p.runnerEscaped, p.result = true, "win" end
        end
        self:Finish("objectives_completed", false)
    else self:SetPhase("extraction", "objectives_completed") end
    return true
end
function Round:Escape(id)
    local p = self.players[id]
    if not p or not p.connected or not p.alive then return false end
    if p.role == "runner" and (self.phase == "extraction" or self.phase == "withdrawal") then
        p.runnerEscaped, p.result, p.alive, p.respawnAt = true, "win", false, nil
        self:Emit("runner_escaped", {playerId=id})
        if self.config.death_mode == "special_forces" then
            self:SetRole(p, "special_forces", true)
            self:Emit("player_respawn", {playerId=id, role="special_forces"})
        else self:SetRole(p, "observer", false) end
        self:CheckRunners()
        return true
    elseif p.role == "special_forces" and self.phase == "withdrawal" then
        p.sfEscaped, p.alive, p.result, p.respawnAt = true, false, "win", nil
        self:Emit("sf_escaped", {playerId=id})
        self:SetRole(p, "observer", false)
        self:CheckWithdrawal()
        return true
    end
    return false
end
function Round:Tick(now)
    self.now = now
    if not self:IsRunning() then return end
    if self.deadline and now >= self.deadline then
        self:Emit("round_deadline")
        self:Finish("deadline", true)
        return
    end
    for _, p in pairs(self.players) do
        if p.connected and p.respawnAt and now >= p.respawnAt then
            p.respawnAt, p.alive, p.hitsRemaining = nil, true, self.config.runner_hits
            self:Emit("player_respawn", {playerId=p.id, role=p.role})
        end
    end
end
return Round
