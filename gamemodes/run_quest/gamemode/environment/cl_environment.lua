local revision=0
net.Receive("rq_lightmap",function()
    local data=net.ReadTable()
    revision=revision+1
    local expected=revision
    for i,delay in ipairs({0.25,1}) do
        timer.Create("RunQuest.LightRefresh"..i,delay,1,function()
            if expected==revision then render.RedownloadAllLightmaps(true,true) end
        end)
    end
end)
