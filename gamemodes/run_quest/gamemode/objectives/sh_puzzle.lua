RunQuest = RunQuest or {}
RunQuest.Puzzle = {}
local P = RunQuest.Puzzle
local COLORS = {
    { 235, 65, 65 }, { 70, 165, 245 }, { 75, 215, 110 },
    { 250, 210, 60 }, { 195, 95, 235 }, { 245, 145, 50 }
}

local function integer(value, low, high)
    return type(value) == "number" and value == value and value % 1 == 0 and value >= low and value <= high
end

-- A transformed serpentine route partitioned into disjoint paths guarantees
-- that every generated board has a solution. Full coverage is not required.
function P.Generate(size, difficulty, seed)
    size = integer(size, 3, 12) and size or 6
    local randomState = math.floor(tonumber(seed) or 1) % 2147483647
    local function random(maximum)
        randomState = (randomState * 48271) % 2147483647
        return (randomState % maximum) + 1
    end
    local transform = random(8) - 1
    local route = {}
    for y = 1, size do
        for column = 1, size do
            local x = y % 2 == 1 and column or size + 1 - column
            local ty = y
            if transform % 2 == 1 then x = size + 1 - x end
            if math.floor(transform / 2) % 2 == 1 then ty = size + 1 - ty end
            if math.floor(transform / 4) == 1 then x, ty = ty, x end
            route[#route + 1] = { x = x, y = ty }
        end
    end
    local count = ({ easy = 2, normal = 3, hard = 6 })[difficulty] or 3
    count = math.min(count, math.floor(size * size / 3))
    local board, solution = { size = size, pairs = {} }, {}
    local cursor = 1
    for index = 1, count do
        local remaining = #route - cursor + 1
        local groups = count - index + 1
        local length = math.floor(remaining / groups)
        if groups > 1 then
            local wiggle = math.min(2, length - 3)
            if wiggle > 0 then length = length + random(wiggle * 2 + 1) - wiggle - 1 end
            length = math.max(3, math.min(length, remaining - (groups - 1) * 3))
        else length = remaining end
        local id = "pair" .. index
        local path = {}
        for offset = 0, length - 1 do path[#path + 1] = route[cursor + offset] end
        board.pairs[index] = { id = id, color = COLORS[index], a = path[1], b = path[#path] }
        solution[id] = path
        cursor = cursor + length
    end
    return board, solution
end

local function cell(value, size)
    if type(value) ~= "table" then return nil end
    local x, y = value.x or value[1], value.y or value[2]
    if not integer(x, 1, size) or not integer(y, 1, size) then return nil end
    return x, y
end

function P.Validate(board, paths)
    if type(board) ~= "table" or not integer(board.size, 3, 12) or type(board.pairs) ~= "table" then
        return false, "invalid_board"
    end
    if type(paths) ~= "table" then return false, "missing_paths" end
    local known, count = {}, 0
    for _, pair in ipairs(board.pairs) do known[pair.id] = true end
    for id in pairs(paths) do
        count = count + 1
        if count > #board.pairs or not known[id] then return false, "unexpected_pair" end
    end
    if count ~= #board.pairs then return false, "missing_pair" end
    local occupied = {}
    for _, pair in ipairs(board.pairs) do
        local path = paths[pair.id]
        if type(path) ~= "table" or #path < 2 or #path > board.size * board.size then
            return false, "invalid_path_length"
        end
        local cells = 0
        for key in pairs(path) do
            cells = cells + 1
            if cells > #path or not integer(key, 1, #path) then return false, "invalid_path_array" end
        end
        local firstX, firstY = cell(path[1], board.size)
        local lastX, lastY = cell(path[#path], board.size)
        local forward = firstX == pair.a.x and firstY == pair.a.y and lastX == pair.b.x and lastY == pair.b.y
        local reverse = firstX == pair.b.x and firstY == pair.b.y and lastX == pair.a.x and lastY == pair.a.y
        if not forward and not reverse then return false, "wrong_endpoints" end
        local previousX, previousY
        for _, point in ipairs(path) do
            local x, y = cell(point, board.size)
            if not x then return false, "outside_grid" end
            local key = x .. ":" .. y
            if occupied[key] then return false, "intersection" end
            if previousX and math.abs(x - previousX) + math.abs(y - previousY) ~= 1 then
                return false, "non_adjacent"
            end
            occupied[key] = pair.id
            previousX, previousY = x, y
        end
    end
    return true
end
