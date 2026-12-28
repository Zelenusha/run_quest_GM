GM.Name = "Run Quest"
GM.Author = "Run Quest contributors"
GM.Email = ""
GM.Website = "https://github.com/Zelenusha/run_quest_GM"
DeriveGamemode("sandbox")
RunQuest = RunQuest or {}
RunQuest.Version = "0.1.0-dev"
include("config/sh_schema.lua")
include("core/sh_round.lua")
include("monsters/sh_monsters.lua")
include("items/sh_items.lua")
include("items/sh_loadout_editor.lua")
include("objectives/sh_puzzle.lua")
include("objectives/sh_movement.lua")
include("players/sh_movement.lua")
include("players/sh_rules.lua")
include("radar/sh_math.lua")
