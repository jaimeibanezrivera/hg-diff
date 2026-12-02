-- Colours the lanes of the `hg log -G` graph. A lane takes the colour of the last commit
-- drawn on it, so a branch keeps one colour from its commits down to the connectors.
-- Positions are 1-based character columns of the graph text (which is plain ASCII).
local M = {}

-- Lanes whose commit is above the loaded page have no known colour.
local UNKNOWN = "HgDiffLogGraph"

local State = {}
State.__index = State

function M.new()
    return setmetatable({ lanes = {} }, State)
end

-- Turns a per-column list of groups into { { from, to, group }, ... } byte ranges
-- (0-based, `to` exclusive), joining neighbours that share a group and skipping spaces.
local function ranges(text, groups)
    local out = {}
    local i = 1
    while i <= #text do
        local group = groups[i]
        if group and text:sub(i, i) ~= " " then
            local j = i
            while j < #text and groups[j + 1] == group and text:sub(j + 1, j + 1) ~= " " do
                j = j + 1
            end
            table.insert(out, { i - 1, j, group })
            i = j + 1
        else
            i = i + 1
        end
    end
    return out
end

-- A row with a commit, e.g. "| o  " or "+---o ". The node takes the commit's group, as do
-- the horizontal "+---" pieces that lead to it; "|" lanes keep the colour they already had.
function State:commit(graph_text, group)
    local node = graph_text:find("[o@x*]")
    local groups = {}
    for i = 1, #graph_text do
        local char = graph_text:sub(i, i)
        if i == node then
            groups[i] = group
            self.lanes[i] = group
        elseif char == "+" or char == "-" then
            groups[i] = group
        elseif char ~= " " then
            groups[i] = self.lanes[i] or UNKNOWN
        end
    end
    return ranges(graph_text, groups)
end

-- A row without a commit, e.g. "| |\" or "|/ /". A "\" starts a new lane that inherits the
-- colour of the lane to its left; a "/" folds the lane on its right into the one on its left.
function State:connector(text)
    local lanes = self.lanes
    local groups, opened, closed, targets = {}, {}, {}, {}

    for i = 1, #text do
        local char = text:sub(i, i)
        if char == "\\" then
            groups[i] = lanes[i - 1] or UNKNOWN
            opened[i + 1] = groups[i]
        elseif char == "/" then
            groups[i] = lanes[i + 1] or UNKNOWN
            closed[i + 1] = true
            targets[i - 1] = true
            if not lanes[i - 1] then
                opened[i - 1] = groups[i]
            end
        elseif char ~= " " then
            groups[i] = lanes[i] or UNKNOWN
        end
    end

    for column in pairs(closed) do
        if not targets[column] then
            lanes[column] = nil
        end
    end
    for column, group in pairs(opened) do
        lanes[column] = group
    end
    return ranges(text, groups)
end

return M
