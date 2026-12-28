include("shared.lua")
local colors={cargo=Color(240,210,75),generator=Color(100,180,255),monster=Color(255,70,80),evacuation=Color(70,255,140)}

-- Group only pointers that would overlap on the dial. Rebuild once per packet.
local lastTargets,groups,centerCount
local function drawBearing(group,viewYaw)
    local x,y=RunQuest.RadarMath.ScreenDirection(group.bearing,viewYaw)
    -- Every pointer has the same radius. Its angle follows the player's view.
    draw.NoTexture()
    -- Split a shared pointer into a wedge for each category.
    local width=2*group.halfWidth/#group.kinds
    for i,kind in ipairs(group.kinds) do
        local a,b=group.halfWidth-(i-1)*width,group.halfWidth-i*width
        surface.SetDrawColor(colors[kind] or color_white)
        surface.DrawPoly({
            {x=x*66,y=y*66},
            {x=x*51-y*a,y=y*51+x*a},
            {x=x*51-y*b,y=y*51+x*b}
        })
    end
    if group.count>1 then
        draw.SimpleText("×"..group.count,"DermaDefaultBold",x*40,y*40,color_white,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
    end
end

function SWEP:PostDrawViewModel(vm)
    local owner=self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() or not RunQuest or not RunQuest.ClientState then return end
    -- Physical screen plane attached to the held viewmodel, rather than a menu panel.
    local angle=owner:EyeAngles()
    local viewYaw=angle.y
    local position=owner:EyePos()+angle:Forward()*21+angle:Right()*5-angle:Up()*6
    angle:RotateAroundAxis(angle:Right(),70); angle:RotateAroundAxis(angle:Up(),-90)
    cam.Start3D2D(position,angle,0.027)
    surface.SetDrawColor(4,18,16,255); surface.DrawRect(-110,-90,220,180)
    local config=RunQuest.ClientState.config or {}
    local direction=(RunQuest.RadarMode or config.radar_mode)=="direction"
    local targets=RunQuest.RadarTargets or {}
    local fresh=RunQuest.RadarReceivedAt and CurTime()-RunQuest.RadarReceivedAt<2
    local radius=config.radar_radius or 2000
    if direction then
        surface.DrawCircle(0,0,57,40,115,85,255)
        if fresh then
            if targets~=lastTargets then
                groups,centerCount=RunQuest.RadarMath.Pointers(targets)
                lastTargets=targets
            end
            for _,group in ipairs(groups) do drawBearing(group,viewYaw) end
            if centerCount>0 then
                -- No horizontal direction, e.g. targets directly above the player.
                surface.DrawCircle(0,0,8,200,255,220,255)
                if centerCount>1 then draw.SimpleText("×"..centerCount,"DermaDefaultBold",0,10,color_white,TEXT_ALIGN_CENTER) end
            end
        end
    else
        for i=1,3 do surface.DrawCircle(0,0,i*26,40,115,85,255) end
    end
    if fresh and not direction then
        local yaw=math.rad(90-viewYaw)
        for _,target in ipairs(targets) do
            if isvector(target.pos) then
                local delta=target.pos-owner:GetPos()
                local x=(delta.x*math.cos(yaw)-delta.y*math.sin(yaw))/radius*75
                local y=-(delta.x*math.sin(yaw)+delta.y*math.cos(yaw))/radius*75
                surface.SetDrawColor(colors[target.kind] or color_white); surface.DrawRect(x-3,y-3,6,6)
            end
        end
    end
    surface.SetDrawColor(200,255,220); surface.DrawRect(-2,-2,4,4)
    local title=direction and "НАПРАВЛЕНИЕ" or "RADAR · "..radius
    draw.SimpleText(title,"DermaDefault",0,-85,Color(120,255,180),TEXT_ALIGN_CENTER)
    local status=RunQuest.RadarStatus
    local message=not fresh and "Нет сигнала" or
        (status=="error" or status=="objectives_unavailable") and "Ошибка данных" or
        status=="inactive" and "Раунд не идёт" or #targets==0 and "Целей в радиусе нет"
    if message then draw.SimpleText(message,"DermaDefault",0,73,Color(180,230,200),TEXT_ALIGN_CENTER) end
    cam.End3D2D()
end
