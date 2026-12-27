SWEP.Base="weapon_base"
SWEP.PrintName="Радар Run Quest"
SWEP.Author="Run Quest"
SWEP.Spawnable=false
SWEP.UseHands=true
SWEP.ViewModel="models/weapons/c_slam.mdl"
SWEP.WorldModel="models/weapons/w_slam.mdl"
SWEP.HoldType="slam"
SWEP.DrawAmmo=false
SWEP.Primary.ClipSize=-1
SWEP.Primary.DefaultClip=-1
SWEP.Primary.Automatic=false
SWEP.Primary.Ammo="none"
SWEP.Secondary.ClipSize=-1
SWEP.Secondary.DefaultClip=-1
SWEP.Secondary.Automatic=false
SWEP.Secondary.Ammo="none"
function SWEP:Initialize() self:SetHoldType("slam") end
function SWEP:PrimaryAttack() end
function SWEP:SecondaryAttack() end
function SWEP:Reload() end
