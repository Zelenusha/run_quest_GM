local RQ=RunQuest
local categories={}

-- A private copy of the Pills tab exposes packs without touching the actual Q
-- tree. Inspect only the category nodes and never click icons or utility nodes.
local function collect(panel, names)
    if panel.GetContentType and panel:GetContentType()=="pill" then
        local name=(panel.m_MaterialName or ""):match("^pills/(.+)%.png$")
        if name and RQ.Schema.ValidMonsterId("pill:"..name,"player") then
            names[name]=true
        end
        return
    end
    for _,child in ipairs(panel:GetChildren()) do collect(child,names) end
end

function RQ.Monsters.PillHints()
    local tab=spawnmenu.GetCreationTabs().Pills
    if not tab or not tab.Function or not pk_pills then return end
    local ok,content=pcall(tab.Function)
    if not ok or not IsValid(content) then return end
    -- Leave room for typed net.WriteTable keys and the action envelope.
    local names,budget={},20000
    categories={}
    local function scan()
        local root=content.ContentNavBar.Tree:Root()
        for _,section in ipairs(root:GetChildNodes()) do
            if section:GetText()=="Categories" then
                for _,node in ipairs(section:GetChildNodes()) do
                    if node.DoPopulate and pcall(node.DoPopulate,node) and IsValid(node.SpawnPanel) then
                        local pack={}
                        collect(node.SpawnPanel,pack)
                        for name in pairs(pack) do
                            if not categories[name] and #names<512 and budget>=#name+12 then
                                names[#names+1]=name
                                budget=budget-#name-12
                                categories[name]=node:GetText()
                            end
                        end
                    end
                end
            end
        end
    end
    local success=pcall(scan)
    content:Remove()
    if success then return names end
end

function RQ.Monsters.ApplyPillCategories(providers)
    for _,entry in ipairs(providers or {}) do
        local pack=categories[entry.pill]
        if pack and pack~="" and entry.id~="adam" then entry.category=pack end
    end
end
