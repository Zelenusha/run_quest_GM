AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")
include("shared.lua")
function ENT:Initialize()
    self:SetModel("models/props_c17/consolebox01a.mdl")
    self:PhysicsInit(SOLID_VPHYSICS); self:SetMoveType(MOVETYPE_NONE); self:SetSolid(SOLID_VPHYSICS)
    self:SetUseType(SIMPLE_USE)
end
function ENT:Use(ply) if IsValid(ply) and ply:IsPlayer() then RunQuest.Objectives.UseGenerator(self,ply) end end
