local RQ=RunQuest
-- The current snapshot is authoritative even for late joins and maps whose
-- baked lighting is unaffected by the server's lightstyle. Draw before the
-- HUD, independently of the user's post-processing settings.
hook.Add("PreDrawHUD","RunQuest.Night",function()
    local s=RQ.ClientState
    if not s or not s.config or s.config.lighting~="night" or not RQ.PlayerRules.IsRunning(s.phase) then return end
    cam.Start2D()
    surface.SetDrawColor(5,16,44,155)
    surface.DrawRect(0,0,ScrW(),ScrH())
    cam.End2D()
end)

local revision=0
net.Receive("rq_lightmap",function()
    net.ReadTable()
    revision=revision+1
    local expected=revision
    for i,delay in ipairs({0.25,1}) do
        timer.Create("RunQuest.LightRefresh"..i,delay,1,function()
            if expected==revision then render.RedownloadAllLightmaps(true,true) end
        end)
    end
end)
