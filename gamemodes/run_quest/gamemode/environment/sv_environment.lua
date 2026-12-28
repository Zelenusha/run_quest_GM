local RQ=RunQuest
-- Keep the original map values across a Lua refresh during a night round.
RQ.Environment=RQ.Environment or {revision=0}
local E=RQ.Environment
local filterOnly="На этой карте доступен только ночной фильтр. Освещение и небо карты останутся прежними."
local fields={"TopColor","BottomColor","DuskIntensity","SunSize","DrawStars","StarTexture","StarLayers","StarScale","StarFade","HDRScale"}
local function publish(ply)
    E.revision=E.revision+1
    net.Start("rq_lightmap"); net.WriteTable({revision=E.revision,mode=E.mode or "day"})
    if IsValid(ply) then net.Send(ply) else net.Broadcast() end
end
function E.Apply(mode)
    if mode=="day" then E.Restore(); return true end
    -- The round bridge broadcasts this warning while continuing the round.
    -- All clients can still apply the night filter from the round snapshot.
    if game.GetMap()~="gm_construct" then return false,filterOnly end
    local sun
    for _,ent in ipairs(ents.FindByName("sun_light")) do if ent:GetClass()=="light_environment" then sun=ent; break end end
    if not IsValid(sun) then return false,filterOnly end
    if not E.baseline then
        local sky=ents.FindByClass("env_skypaint")[1]
        local style=tonumber(sun:GetInternalVariable("m_iStyle")) or tonumber(sun:GetKeyValues().style)
        if style~=33 or not IsValid(sky) then return false,filterOnly end
        local pattern=sun:GetInternalVariable("m_iszPattern")
        E.baseline={sun=sun,sky=sky,values={},suns={},pattern=type(pattern)=="string" and pattern~="" and pattern or "m"}
        for _,key in ipairs(fields) do E.baseline.values[key]=sky["Get"..key](sky) end
        for _,ent in ipairs(ents.FindByClass("env_sun")) do E.baseline.suns[#E.baseline.suns+1]={ent=ent,on=ent:GetInternalVariable("m_bOn")~=false}; ent:Fire("TurnOff","",0) end
    end
    local b=E.baseline
    b.sun:Fire("SetPattern","b",0); engine.LightStyle(33,"b")
    b.sky:SetTopColor(Vector(0.005,0.009,0.025)); b.sky:SetBottomColor(Vector(0.015,0.02,0.04))
    b.sky:SetDuskIntensity(0); b.sky:SetSunSize(0); b.sky:SetDrawStars(true)
    b.sky:SetStarTexture("skybox/starfield"); b.sky:SetStarLayers(1); b.sky:SetStarScale(0.5); b.sky:SetStarFade(1.5); b.sky:SetHDRScale(0.56)
    E.mode="night"
    timer.Create("RunQuest.LightPublish",0.1,1,publish)
    return true
end
function E.Restore()
    local b=E.baseline
    if not b then return end
    if IsValid(b.sun) then b.sun:Fire("SetPattern",b.pattern,0); engine.LightStyle(33,b.pattern) end
    if IsValid(b.sky) then for _,key in ipairs(fields) do b.sky["Set"..key](b.sky,b.values[key]) end end
    for _,saved in ipairs(b.suns) do if IsValid(saved.ent) then saved.ent:Fire(saved.on and "TurnOn" or "TurnOff","",0) end end
    E.baseline=nil; E.mode="day"
    timer.Create("RunQuest.LightPublish",0.1,1,publish)
end
hook.Add("PlayerInitialSpawn","RunQuest.LightLateJoin",function(ply)
    timer.Simple(5,function() if IsValid(ply) and E.baseline then publish(ply) end end)
end)
