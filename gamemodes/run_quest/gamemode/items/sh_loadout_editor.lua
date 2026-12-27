RunQuest = RunQuest or {}
local E = {}
E.__index = E
RunQuest.LoadoutEditor = E
local keys = {runner_loadout=true, sf_loadout=true, world_items=true}
local function copy(t) return RunQuest.Schema.Copy(t) end
local upper = {"А","Б","В","Г","Д","Е","Ё","Ж","З","И","Й","К","Л","М","Н","О","П","Р","С","Т","У","Ф","Х","Ц","Ч","Ш","Щ","Ъ","Ы","Ь","Э","Ю","Я"}
local lower = {"а","б","в","г","д","е","ё","ж","з","и","й","к","л","м","н","о","п","р","с","т","у","ф","х","ц","ч","ш","щ","ъ","ы","ь","э","ю","я"}
function E.Fold(text)
    text=tostring(text or ""):gsub("[A-Z]",function(c) return string.char(c:byte()+32) end)
    for i,letter in ipairs(upper) do text=text:gsub(letter,lower[i]) end
    return text
end
function E.new(settings,resolveName)
    local self=setmetatable({values={},catalog={},entries={},resolveName=resolveName or tostring},E)
    for key in pairs(keys) do self.values[key]=copy(settings[key] or {}) end
    return self
end
function E:SetCatalog(catalog)
    self.catalog,self.entries={},{}
    for _,kind in ipairs({"weapons","entities"}) do
        for _,raw in ipairs(catalog[kind] or {}) do
            if RunQuest.Items.IsClassName(raw.class) and not self.entries[raw.class] then
                local entry={class=raw.class,name=self.resolveName(type(raw.name)=="string" and raw.name or raw.class),
                    category=self.resolveName(type(raw.category)=="string" and raw.category or (kind=="weapons" and "Оружие" or "Предметы")),
                    model=raw.model,kind=kind}
                entry.search=E.Fold(entry.name.." "..entry.class.." "..entry.category)
                self.entries[entry.class]=entry
                self.catalog[#self.catalog+1]=entry
            end
        end
    end
    table.sort(self.catalog,function(a,b)
        local an,bn=E.Fold(a.name),E.Fold(b.name)
        return an==bn and a.class<b.class or an<bn
    end)
end
function E:GetChoices(key,query,category)
    local out={}
    query=E.Fold(query)
    for _,entry in ipairs(self.catalog) do
        if (key=="world_items" or entry.kind=="weapons") and
            (not category or category=="" or category==entry.category) and entry.search:find(query,1,true) then
            out[#out+1]=entry
        end
    end
    return out
end
function E:Contains(key,class)
    for _,row in ipairs(self.values[key] or {}) do if row.class==class then return true end end
    return false
end
function E:Add(key,class)
    local rows,entry=self.values[key],self.entries[class]
    if not keys[key] or not entry or (key~="world_items" and entry.kind~="weapons") then return false,"Предмет недоступен для этого набора" end
    if self:Contains(key,class) then return false,"Этот предмет уже добавлен" end
    if #rows>=(key=="world_items" and 128 or 64) then return false,"Достигнут лимит набора" end
    rows[#rows+1]=key=="world_items" and {class=class,count=1,respawn=0} or {class=class,ammo=0}
    return true
end
function E:Remove(key,index)
    if not keys[key] or not self.values[key][index] then return false end
    table.remove(self.values[key],index)
    return true
end
function E:SetNumber(key,index,field,value)
    local row=keys[key] and self.values[key][index]
    local limit=field=="ammo" and key~="world_items" and {0,10000,true} or
        key=="world_items" and (field=="count" and {1,100,true} or field=="respawn" and {0,86400,false})
    if not row or not limit or type(value)~="number" or value~=value or value<limit[1] or value>limit[2] or
        (limit[3] and value~=math.floor(value)) then return false end
    row[field]=value
    return true
end
function E:GetValue(key) return copy(self.values[key] or {}) end
function E:Export()
    local out={}
    for key in pairs(keys) do out[key]=self:GetValue(key) end
    return out
end
return E
