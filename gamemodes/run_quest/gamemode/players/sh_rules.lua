RunQuest.PlayerRules={}
local P=RunQuest.PlayerRules
function P.IsRunning(phase) return phase=="active" or phase=="extraction" or phase=="withdrawal" end
function P.CanNoclip(phase,isAdmin,wantsOn)
    return not wantsOn or (not P.IsRunning(phase) and isAdmin==true)
end
function P.CanInteract(phase,record,engineAlive,noclip)
    return P.IsRunning(phase) and record~=nil and record.alive==true and engineAlive==true and not noclip and
        (record.role=="runner" or record.role=="special_forces")
end
function GM:PlayerNoClip(ply,on)
    if not IsValid(ply) then return false end
    local phase=SERVER and RunQuest.Game and RunQuest.Game.GetState().phase or
        (RunQuest.ClientState and RunQuest.ClientState.phase) or "preparation"
    return P.CanNoclip(phase,ply:IsAdmin(),on)
end
hook.Add("PlayerNoClip","RunQuest.BlockRoundNoclip",function(ply,on)
    local phase=SERVER and RunQuest.Game and RunQuest.Game.GetState().phase or
        (RunQuest.ClientState and RunQuest.ClientState.phase)
    if phase and P.IsRunning(phase) and on then return false end
end)
return P
