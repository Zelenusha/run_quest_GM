include("shared.lua")
local colors={cargo=Color(240,210,75),generator=Color(100,180,255),monster=Color(255,70,80),evacuation=Color(70,255,140)}
function SWEP:PostDrawViewModel(vm)
    local owner=self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() or not RunQuest or not RunQuest.ClientState then return end
    -- Physical screen plane attached to the held viewmodel, rather than a menu panel.
    local angle=owner:EyeAngles()
    local position=owner:EyePos()+angle:Forward()*21+angle:Right()*5-angle:Up()*6
    angle:RotateAroundAxis(angle:Right(),70); angle:RotateAroundAxis(angle:Up(),-90)
    cam.Start3D2D(position,angle,0.027)
    surface.SetDrawColor(4,18,16,255); surface.DrawRect(-110,-90,220,180)
    surface.SetDrawColor(40,115,85,255)
    for i=1,3 do surface.DrawCircle(0,0,i*26,40,115,85,255) end
    local radius=(RunQuest.ClientState.config or {}).radar_radius or 2000
    if CurTime()-(RunQuest.RadarReceivedAt or 0)<2 then
        for _,target in ipairs(RunQuest.RadarTargets or {}) do
            if isvector(target.pos) then
                local delta=target.pos-owner:GetPos(); local yaw=math.rad(-owner:EyeAngles().y+90)
                local x=(delta.x*math.cos(yaw)-delta.y*math.sin(yaw))/radius*75
                local y=-(delta.x*math.sin(yaw)+delta.y*math.cos(yaw))/radius*75
                surface.SetDrawColor(colors[target.kind] or color_white); surface.DrawRect(x-3,y-3,6,6)
            end
        end
    end
    surface.SetDrawColor(200,255,220); surface.DrawRect(-2,-2,4,4)
    draw.SimpleText("RADAR · "..radius,"DermaDefault",0,-85,Color(120,255,180),TEXT_ALIGN_CENTER)
    local status=RunQuest.RadarStatus
    local message=CurTime()-(RunQuest.RadarReceivedAt or 0)>2 and "Нет сигнала" or
        (status=="error" or status=="objectives_unavailable") and "Ошибка данных" or
        status=="inactive" and "Раунд не идёт" or #RunQuest.RadarTargets==0 and "Целей в радиусе нет"
    if message then draw.SimpleText(message,"DermaDefault",0,73,Color(180,230,200),TEXT_ALIGN_CENTER) end
    cam.End3D2D()
end
