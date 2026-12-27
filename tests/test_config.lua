local disk={}
local failWrite=false
file={CreateDir=function() end,Write=function(path,value)
    if not failWrite and path:sub(-5)==".json" then disk[path]=value end
end,Read=function(path) return disk[path] end,Exists=function(path) return disk[path]~=nil end,
Delete=function(path) disk[path]=nil end,Rename=function(old,new) disk[new]=disk[old]; disk[old]=nil end,
Find=function() return {} end}
util.TableToJSON=function(value) return json_encode(value) end
util.JSONToTable=function(value) return json_decode(value) end
FCVAR_ARCHIVE=0
CreateConVar=function(_,default)
    local cv={value=default}
    function cv:GetString() return self.value end
    function cv:GetBool() return self.value=="1" end
    function cv:GetFloat() return tonumber(self.value) or 0 end
    function cv:SetString(value) self.value=value end
    return cv
end
concommand={Add=function() end}
assert(loadstring(read_source("gamemodes/run_quest/gamemode/config/sv_config.lua")))()
local C,S=RunQuest.Config,RunQuest.Schema
local function check(name,fn) fn(); print("PASS "..name) end
check("preset save applies and stores the edited equipment in one transaction",function()
    local draft=S.Defaults(); draft.runner_loadout={{class="weapon_light",ammo=0}}; draft.world_items={{class="item_battery",count=4,respawn=20}}
    assert(C.SavePreset("equipment",draft))
    assert(C.Get().runner_loadout[1].class=="weapon_light")
    assert(C.Get().world_items[1].count==4)
    local saved=json_decode(disk["run_quest/presets/equipment.json"])
    assert(saved.settings.world_items[1].respawn==20 and saved.settings.bunnyhop_enabled)
    C.Apply(S.Defaults()); assert(#C.Get().runner_loadout==0)
    assert(C.LoadPreset("equipment") and C.Get().runner_loadout[1].class=="weapon_light")
end)
check("invalid drafts and failed writes do not apply partial settings",function()
    local before=C.Get()
    local invalid=S.Defaults(); invalid.runner_loadout={{class="weapon_light",ammo=-1}}
    assert(not C.SavePreset("invalid",invalid))
    assert(C.Get().runner_loadout[1].class==before.runner_loadout[1].class)
    assert(not disk["run_quest/presets/invalid.json"])
    local draft=S.Defaults(); draft.monster_health=555
    assert(not C.SavePreset("../bad",draft) and C.Get().monster_health==before.monster_health)
    failWrite=true; assert(not C.SavePreset("io_error",draft)); failWrite=false
    assert(C.Get().monster_health==before.monster_health)
end)
