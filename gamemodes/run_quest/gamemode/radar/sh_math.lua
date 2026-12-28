local M = {}
RunQuest.RadarMath = M

-- Source yaw increases to the left. VGUI's positive axes point right and down.
function M.Bearing(dx, dy)
    if dx == 0 and dy == 0 then return nil end
    return math.deg(math.atan2(dy, dx))
end

function M.ScreenDirection(bearing, viewYaw)
    if bearing == nil then return 0, 0 end
    local relative = math.rad(bearing - viewYaw)
    return -math.sin(relative), -math.cos(relative)
end

-- A four-degree arc is about four pixels on the radar dial. Only merge
-- indistinguishable headings, including those on opposite sides of zero.
function M.Pointers(targets)
    local sorted, groups, center = {}, {}, 0
    for _, target in ipairs(targets) do
        if type(target.bearing) == "number" then
            sorted[#sorted+1] = {angle=target.bearing % 360, kind=target.kind}
        elseif not target.pos then
            center = center + 1
        end
    end
    table.sort(sorted, function(a,b) return a.angle < b.angle end)
    local start, gap = 1, 0
    for i, current in ipairs(sorted) do
        local previous = i == 1 and sorted[#sorted].angle - 360 or sorted[i-1].angle
        if current.angle - previous > gap then start, gap = i, current.angle - previous end
    end
    for i=start, start+#sorted-1 do
        local target = sorted[(i-1) % #sorted + 1]
        local angle = target.angle + (i > #sorted and 360 or 0)
        local group = groups[#groups]
        if not group or angle - group.first >= 4 then
            group = {first=angle, count=0, kinds={}, seen={}}
            groups[#groups+1] = group
        end
        group.count = group.count + 1
        group.bearing = (group.first + angle) / 2
        if not group.seen[target.kind] then
            group.seen[target.kind] = true
            group.kinds[#group.kinds+1] = target.kind
        end
    end
    -- Narrow the base when two pointers are close. Tips stay on the same ring.
    for i, group in ipairs(groups) do
        local prev = i == 1 and groups[#groups].bearing - 360 or groups[i-1].bearing
        local following = i == #groups and groups[1].bearing + 360 or groups[i+1].bearing
        group.halfWidth = math.min(7, 0.42 * math.min(group.bearing-prev, following-group.bearing))
        table.sort(group.kinds)
    end
    return groups, center
end

return M
