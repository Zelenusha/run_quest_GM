AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")
include("shared.lua")
function ENT:Initialize()
    self:SetModel(self.RQModel or "models/props_junk/gascan001a.mdl")
    self:PhysicsInit(SOLID_VPHYSICS); self:SetMoveType(MOVETYPE_VPHYSICS); self:SetSolid(SOLID_VPHYSICS)
    self:SetUseType(SIMPLE_USE)
    local phys=self:GetPhysicsObject(); if IsValid(phys) then phys:Wake() end
end
function ENT:Use(ply) if IsValid(ply) and ply:IsPlayer() then RunQuest.Objectives.UseCargo(self,ply) end end
