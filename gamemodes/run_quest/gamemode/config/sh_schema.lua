RunQuest = RunQuest or {}
local S = { Fields = {}, ByKey = {}, Version = 1 }
RunQuest.Schema = S

local function field(key, kind, default, label, group, options)
    local f = options or {}
    f.key, f.kind, f.default, f.label, f.group = key, kind, default, label, group
    f.prototype = true -- Initial values are engineering defaults, not new game rules.
    S.Fields[#S.Fields + 1], S.ByKey[key] = f, f
end
local function enum(key, default, choices, label, group)
    field(key, "enum", default, label, group, { choices = choices })
end
local function number(key, default, min, max, label, group, integer)
    field(key, "number", default, label, group, { min = min, max = max, integer = integer })
end
enum("monster_control", "player", {"player", "ai"}, "Управление монстром", "Монстр")
S.ByKey.monster_control.labels = {player="Игрок · Pills", ai="ИИ · NPC и NextBot"}
field("monster_provider", "string", "adam", "Монстр", "Монстр")
number("monster_health", 10000, 1, 10000000, "Здоровье монстра", "Монстр", true)
enum("monster_weapon_mode", "damage", {"damage", "stun", "immune"}, "Воздействие оружия", "Монстр")
enum("monster_death", "runners_win", {"runners_win", "respawn"}, "Смерть монстра", "Монстр")
number("monster_respawn_delay", 10, 0, 600, "Возрождение монстра, сек.", "Монстр")
number("runner_hits", 2, 1, 100, "Ударов до гибели убегающего", "Игроки", true)
field("bunnyhop_enabled", "boolean", true, "Бихоп с сохранением скорости", "Игроки")
enum("death_mode", "spectate", {"spectate", "rescue", "respawn", "special_forces"}, "После гибели", "Игроки")
number("respawn_delay", 15, 0, 600, "Возрождение убегающего, сек.", "Игроки")
number("sf_respawn_delay", 10, 0, 600, "Возрождение спецназа, сек.", "Игроки")
enum("rescue_mode", "in_place", {"in_place", "safe_zone", "item"}, "Способ спасения", "Игроки")
number("rescue_duration", 5, 0, 120, "Длительность спасения, сек.", "Игроки")
field("rescue_item", "string", "weapon_medkit", "Предмет спасения (класс)", "Игроки")
field("use_round_timer", "boolean", false, "Таймер раунда", "Раунд")
number("round_duration", 600, 1, 86400, "Время раунда, сек.", "Раунд")
number("evacuation_duration", 5, 0, 600, "Время в зоне эвакуации, сек.", "Раунд")
number("evacuation_radius", 160, 32, 2048, "Радиус эвакуации", "Раунд")
enum("placement_mode", "manual", {"manual", "auto"}, "Расстановка", "Карта")
field("objective_cargo", "boolean", true, "Доставка предметов", "Задания")
field("objective_generators", "boolean", true, "Генераторы", "Задания")
number("cargo_count", 3, 1, 100, "Количество предметов", "Задания", true)
number("generator_count", 2, 1, 50, "Количество генераторов", "Задания", true)
field("cargo_model", "string", "models/props_junk/gascan001a.mdl", "Модель предмета", "Задания")
enum("objective_combine", "all", {"all", "any"}, "Сочетание заданий", "Задания")
enum("objective_finish", "evacuate", {"evacuate", "instant_win"}, "После выполнения", "Задания")
enum("carry_mode", "inventory", {"hands", "inventory"}, "Переноска", "Задания")
number("carry_limit", 1, 1, 20, "Лимит предметов", "Задания", true)
number("carry_slowdown", 0.2, 0, 0.9, "Доля замедления", "Задания")
number("puzzle_levels", 3, 1, 30, "Уровней генератора", "Генераторы", true)
number("puzzle_size", 5, 3, 10, "Размер поля", "Генераторы", true)
enum("puzzle_difficulty", "normal", {"easy", "normal", "hard"}, "Сложность", "Генераторы")
enum("generator_signal", "sound", {"none", "sound", "marker", "both"}, "Сигнал генератора", "Генераторы")
field("radar_enabled", "boolean", false, "Выдавать радар", "Радар")
enum("radar_mode", "position", {"position", "direction"}, "Отображение целей", "Радар")
S.ByKey.radar_mode.labels = {position="Точки с расстоянием", direction="Только направление"}
number("radar_radius", 2000, 64, 50000, "Радиус радара", "Радар")
field("radar_targets", "list", {"cargo", "generator", "monster", "evacuation"}, "Цели радара", "Радар")
enum("lighting", "day", {"day", "night"}, "Освещение карты", "Атмосфера")
S.ByKey.lighting.labels = {day="День", night="Ночь"}
field("interference_enabled", "boolean", false, "Помехи камеры", "Атмосфера")
number("interference_strength", 0.25, 0, 1, "Сила помех", "Атмосфера")
enum("interference_trigger", "near_monster", {"always", "near_monster", "damage", "chase"}, "Когда появляются помехи", "Атмосфера")
field("fists_enabled", "boolean", true, "Выдавать «Кулаки» убегающим и спецназу при появлении", "Снаряжение", {editor="equipment"})
field("runner_loadout", "list", {}, "Снаряжение убегающего", "Снаряжение", {editor="equipment"})
field("sf_loadout", "list", {{class="weapon_smg1", ammo=90}}, "Снаряжение спецназа", "Снаряжение", {editor="equipment"})
field("world_items", "list", {}, "Предметы карты", "Снаряжение", {editor="equipment"})

function S.Copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = S.Copy(v) end
    return out
end
function S.Defaults()
    local out = {}
    for _, f in ipairs(S.Fields) do out[f.key] = S.Copy(f.default) end
    return out
end
local function contains(list, value)
    for _, v in ipairs(list) do if v == value then return true end end
    return false
end
local function validClass(value)
    return type(value) == "string" and #value <= 100 and value:match("^[%w_]+$") ~= nil
end
function S.ValidMonsterId(value, control)
    if value=="adam" then return control=="player" or control=="ai" end
    if type(value)~="string" or #value>128 then return false end
    local kind,name=value:match("^([a-z]+):([%w_%.%- ]+)$")
    if not name or name:find("..",1,true) or name:match("^ ") or name:match(" $") then return false end
    if kind=="pill" then return control=="player" end
    return control=="ai" and (kind=="nextbot" or kind=="npc")
end
function S.Validate(input)
    if type(input) ~= "table" then return nil, {"Ожидалась таблица настроек"} end
    local out, errors = S.Defaults(), {}
    for key, value in pairs(input) do
        local f, valid = S.ByKey[key], true
        if not f then
            errors[#errors + 1] = "Неизвестная настройка: " .. tostring(key)
        else
            if f.kind == "boolean" then valid = type(value) == "boolean"
            elseif f.kind == "enum" then valid = contains(f.choices, value)
            elseif f.kind == "number" then
                valid = type(value) == "number" and value == value and value >= f.min and value <= f.max
                if valid and f.integer then valid = value == math.floor(value) end
            elseif f.kind == "string" then valid = type(value) == "string" and #value <= 260 and not value:find("[%c]")
            elseif f.kind == "list" then
                valid = type(value) == "table" and #value <= 128
                if valid then
                    for i, row in pairs(value) do
                        if type(i) ~= "number" or i < 1 or i > #value or i ~= math.floor(i) then valid = false; break end
                        if key == "radar_targets" then valid = contains({"cargo", "generator", "monster", "evacuation"}, row)
                        else
                            valid = type(row) == "table" and validClass(row.class)
                            if valid and row.ammo ~= nil then valid = type(row.ammo) == "number" and row.ammo >= 0 and row.ammo <= 10000 and row.ammo == math.floor(row.ammo) end
                            if valid and key == "world_items" then
                                valid = type(row.count) == "number" and row.count >= 1 and row.count <= 100 and row.count == math.floor(row.count)
                                if valid and row.respawn ~= nil then valid = type(row.respawn) == "number" and row.respawn >= 0 and row.respawn <= 86400 end
                            end
                        end
                        if not valid then break end
                    end
                end
            end
            if key == "rescue_item" then valid = valid and validClass(value) end
            if key == "cargo_model" then valid = valid and value:match("^models/.+%.mdl$") ~= nil and not value:find("..", 1, true) and not value:find("[\\:]") end
            if valid then out[key] = S.Copy(value) else errors[#errors + 1] = "Недопустимое значение: " .. key end
        end
    end
    if not S.ValidMonsterId(out.monster_provider,out.monster_control) then
        errors[#errors+1]="Выберите монстра для указанного способа управления"
    end
    if out.death_mode == "respawn" then out.use_round_timer = true end
    if #errors > 0 then return nil, errors end
    return out, errors
end
return S
