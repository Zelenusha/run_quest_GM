RunQuest = RunQuest or {}
RunQuest.Monsters = RunQuest.Monsters or {}
local Monsters = RunQuest.Monsters

Monsters.Adam = { pill = "entity_a", nextbot = "entity_a_nb_stalker",
    model = "models/entity_a/entity_a.mdl", workshop = "3854257795", baseWorkshop = "2992440811" }

function Monsters.GetProviders()
    local library = pk_pills
    local pill = library and library.getPillTable and library.getPillTable(Monsters.Adam.pill)
    local bot = scripted_ents and scripted_ents.GetStored and scripted_ents.GetStored(Monsters.Adam.nextbot)
    local hasBase = library and type(library.apply) == "function" and type(library.getMappedEnt) == "function"
    return { { id = "adam", name = "Adam (Routine)", installed = not not (hasBase and pill and bot),
        workshop = Monsters.Adam.workshop, dependency = Monsters.Adam.baseWorkshop,
        capabilities = { player = not not (hasBase and pill), ai = not not bot,
            health = "adapter_pending_runtime", damage = "adapter_pending_runtime",
            stun = "adapter_pending_runtime", runnerHits = "normalized_by_adapter",
            runtimeVerified = false, primaryAttack = "normalized_strike" } } }
end
