AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
local shared = {"config/sh_schema.lua", "core/sh_round.lua", "monsters/sh_monsters.lua",
    "items/sh_items.lua", "items/sh_loadout_editor.lua", "objectives/sh_puzzle.lua", "objectives/sh_movement.lua",
    "players/sh_movement.lua", "players/sh_rules.lua", "radar/sh_math.lua"}
local client = {"client/cl_pill_catalog.lua", "client/cl_state.lua", "client/cl_hud.lua", "client/cl_spawnpicker.lua", "client/cl_equipment.lua", "client/cl_settings.lua",
    "client/cl_puzzle.lua", "client/cl_effects.lua", "client/cl_helicopter.lua", "environment/cl_environment.lua"}
for _, path in ipairs(shared) do AddCSLuaFile(path) end
for _, path in ipairs(client) do AddCSLuaFile(path) end
include("shared.lua")
include("config/sv_config.lua")
include("map/sv_layout.lua")
include("monsters/sv_monsters.lua")
include("items/sv_items.lua")
include("objectives/sv_objectives.lua")
include("radar/sv_radar.lua")
include("environment/sv_environment.lua")
include("players/sv_players.lua")
include("core/sv_game.lua")
