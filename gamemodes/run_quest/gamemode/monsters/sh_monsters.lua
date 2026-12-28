RunQuest = RunQuest or {}
RunQuest.Monsters = RunQuest.Monsters or {}
local Monsters = RunQuest.Monsters

Monsters.Adam = { pill = "entity_a", nextbot = "entity_a_nb_stalker",
    model = "models/entity_a/entity_a.mdl", workshop = "3854257795", baseWorkshop = "2992440811" }

local function adam()
    local library = pk_pills
    local pill = library and library.getPillTable and library.getPillTable(Monsters.Adam.pill)
    local bot = scripted_ents and scripted_ents.GetStored and scripted_ents.GetStored(Monsters.Adam.nextbot)
    local hasBase = library and type(library.apply) == "function" and type(library.getMappedEnt) == "function"
    return { id = "adam", name = "Adam (Routine)", category="Entity A",
        pill=Monsters.Adam.pill, nextbot=Monsters.Adam.nextbot, installed = not not (hasBase and pill and bot),
        workshop = Monsters.Adam.workshop, dependency = Monsters.Adam.baseWorkshop,
        capabilities = { player = not not (hasBase and pill), ai = not not bot,
            health = "adapter_pending_runtime", damage = "adapter_pending_runtime",
            stun = "adapter_pending_runtime", runnerHits = "normalized_by_adapter",
            runtimeVerified = false, primaryAttack = "normalized_strike" } }
end

local function text(value,fallback)
    if type(value)=="string" and value~="" and #value<=256 then return value end
    return fallback
end

local function pill(name)
    if name==Monsters.Adam.pill or not pk_pills or not pk_pills.getPillTable or
        not pk_pills.apply or not pk_pills.getMappedEnt then return end
    local form=pk_pills.getPillTable(name)
    if not form or form.type~="ply" or not text(form.printName) then return end
    return {id="pill:"..name, name=form.printName, pill=name, installed=true,
        category=text(form.category,"Pills"), icon="pills/"..name..".png",
        capabilities={player=true,ai=false}}
end

local function npc(key,data)
    if type(data)~="table" or not text(data.Class) or data.Class==Monsters.Adam.nextbot then return end
    -- Only keys from the server's NPC registry may map to a spawn class.
    return {id="npc:"..key, name=text(data.Name,key), npcKey=key, nextbot=data.Class, installed=true,
        category=text(data.Category,"NPC"), icon=text(data.IconOverride,"entities/"..key..".png"),
        capabilities={player=false,ai=true}}
end

local function bot(class,stored)
    local data=stored and (stored.t or stored)
    if not data or data.Type~="nextbot" or not data.Spawnable or class==Monsters.Adam.nextbot then return end
    return {id="nextbot:"..class, name=text(data.PrintName,class), nextbot=class, installed=true,
        category=text(data.Category,"NextBot"), icon=text(data.IconOverride,"entities/"..class..".png"),
        capabilities={player=false,ai=true}}
end

function Monsters.Resolve(id,control)
    if not RunQuest.Schema.ValidMonsterId(id,control) then return nil,"Неверный тип монстра" end
    if id=="adam" then
        local provider=adam()
        if provider.capabilities[control] then return provider end
        return nil,"Для этого режима недоступен Adam. Проверьте аддон и Pill Base или выберите другого монстра."
    end
    local kind,key=id:match("^([a-z]+):(.+)$")
    local provider
    if kind=="pill" then provider=pill(key)
    elseif kind=="npc" then provider=npc(key,list.Get("NPC")[key])
    elseif kind=="nextbot" then provider=bot(key,scripted_ents.GetStored(key)) end
    if provider then return provider end
    return nil,"Монстр "..id.." недоступен на сервере. Проверьте аддон или выберите другого монстра."
end

function Monsters.GetProviders(pillNames)
    local out,known,classes={adam()},{},{}
    local function addPill(name)
        if type(name)~="string" or known[name] or not RunQuest.Schema.ValidMonsterId("pill:"..name,"player") then return end
        known[name]=true
        local provider=pill(name)
        if provider then out[#out+1]=provider end
    end
    -- Pill Base exposes lookup by name, but no public iterator. Also consider
    -- names seen in the host's Pills tab for packs without an icon file.
    if pk_pills then
        for _,path in ipairs(file.Find("materials/pills/*.png","GAME") or {}) do addPill(path:sub(1,-5)) end
        if type(pillNames)=="table" then
            for i,name in ipairs(pillNames) do
                if i>512 then break end
                addPill(name)
            end
        end
    end
    for key,data in pairs(list.Get("NPC")) do
        if type(key)=="string" and RunQuest.Schema.ValidMonsterId("npc:"..key,"ai") then
            local provider=npc(key,data)
            if provider then out[#out+1]=provider; classes[provider.nextbot]=true end
        end
    end
    for class,stored in pairs(scripted_ents.GetList()) do
        if type(class)=="string" and not classes[class] and RunQuest.Schema.ValidMonsterId("nextbot:"..class,"ai") then
            local provider=bot(class,stored)
            if provider then out[#out+1]=provider end
        end
    end
    return out
end

function Monsters.Choices(providers,control,query)
    local fold=RunQuest.LoadoutEditor.Fold
    local out,needle={},fold(query)
    for _,p in ipairs(providers or {}) do
        if p.capabilities and p.capabilities[control] and
            (needle=="" or fold(p.name.." "..p.id.." "..(p.category or "").." "..(p.nextbot or "")):find(needle,1,true)) then
            out[#out+1]=p
        end
    end
    table.sort(out,function(a,b)
        if a.id=="adam" or b.id=="adam" then return a.id=="adam" and b.id~="adam" end
        if a.name==b.name then return a.id<b.id end
        return a.name<b.name
    end)
    return out
end
