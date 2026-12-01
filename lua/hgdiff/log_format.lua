-- Turns the parsed log into what the log pane shows: lines, what Enter does on each line,
-- and the ranges to colour. Pure data in, pure data out, so it can be tested without windows.
--
--   731603  jaime    o  message ........ [topic]
--
-- Revision and author sit in fixed-width columns on the left, before the graph. The
-- author, the graph and the topic tag share the commit's colour (see hgdiff.colors).
local colors = require("hgdiff.colors")
local graph = require("hgdiff.graph")

local M = {}

M.PAGE_SIZE = 50
M.WORKING_LABEL = "@  Working copy"
M.MORE_LABEL = string.format("[Enter: load %d older commits]", M.PAGE_SIZE)

-- Gap between the left-hand columns (revision, author) and the graph.
local GAP = "  "
local MAX_AUTHOR_WIDTH = 12

-- Shortens text to fit the pane width, ending with "…" when it is cut.
local function fit(text, width)
    if vim.fn.strdisplaywidth(text) <= width then
        return text
    end
    return vim.fn.strcharpart(text, 0, math.max(width - 1, 0)) .. "…"
end

-- Pads by display width (string.format pads by bytes).
local function pad(text, width)
    return text .. string.rep(" ", math.max(width - vim.fn.strdisplaywidth(text), 0))
end

-- One commit line, with the topic tag kept on the right.
-- Returns the line and the byte ranges of its parts, for colouring:
--   { rev = {from, to}, author = {from, to}, graph_from = n, message = {from, to}, tag = {from, to} }
local function format_commit(entry, width, cols)
    local rev = pad(entry.rev, cols.rev)
    local author = fit(entry.author, cols.author)
    local author_from = #rev + #GAP
    local prefix = rev .. GAP .. pad(author, cols.author) .. GAP
    local message_from = #prefix + #entry.graph
    local left = prefix .. entry.graph .. entry.desc

    local parts = {
        rev = { 0, #entry.rev },
        author = { author_from, author_from + #author },
        graph_from = #prefix,
    }

    if entry.topic == "" then
        left = fit(left, width)
        parts.message = { message_from, #left }
        return left, parts
    end

    local tag = "[" .. entry.topic .. "]"
    left = fit(left, width - vim.fn.strdisplaywidth(tag) - 1)
    local gap = math.max(width - vim.fn.strdisplaywidth(left) - vim.fn.strdisplaywidth(tag), 1)
    parts.message = { message_from, #left }
    parts.tag = { #left + gap, #left + gap + #tag }
    return left .. string.rep(" ", gap) .. tag, parts
end

-- Width of the revision and author columns for these entries.
local function column_widths(entries)
    local cols = { rev = 0, author = 0 }
    for _, entry in ipairs(entries) do
        if entry.rev then
            cols.rev = math.max(cols.rev, #entry.rev)
            cols.author = math.min(math.max(cols.author, vim.fn.strdisplaywidth(entry.author)), MAX_AUTHOR_WIDTH)
        end
    end
    return cols
end

-- entries come from hg.log: commits, and connector lines such as "|\".
-- width is the pane width; color_state is the session's colors.new_state(); limit is the number
-- of commits asked for, so a full page can offer to load older ones.
-- Returns:
--   lines   the text of each line
--   rows    what Enter does on each line: {} (working copy), { rev = ... } or { more = true }
--   marks   { row, from, to, group } ranges to colour
function M.build(entries, width, color_state, limit)
    local cols = column_widths(entries)
    -- Lines without a commit are indented by the width of the left columns, which keeps the
    -- graph aligned.
    local blank = string.rep(" ", cols.rev + #GAP + cols.author + #GAP)

    local lines = { blank .. M.WORKING_LABEL }
    local rows = { [1] = {} }
    local marks = {}
    local commits = 0

    local function mark(row, range, group)
        table.insert(marks, { row, range[1], range[2], group })
    end
    local function mark_graph(row, offset, graph_ranges)
        for _, range in ipairs(graph_ranges) do
            mark(row, { offset + range[1], offset + range[2] }, range[3])
        end
    end

    -- The working copy line is bold, like the checked-out commit below.
    mark(1, { #blank, #lines[1] }, "HgdiffLogCurrent")

    local lanes = graph.new()
    for _, entry in ipairs(entries) do
        if entry.rev then
            local line, parts = format_commit(entry, width, cols)
            table.insert(lines, line)
            local row = #lines
            rows[row] = { rev = entry.rev }
            commits = commits + 1

            local group = colors.for_commit(color_state, entry)
            mark(row, parts.rev, "HgdiffLogRev")
            mark(row, parts.author, group)
            mark_graph(row, parts.graph_from, lanes:commit(entry.graph, group))
            if parts.tag then
                mark(row, parts.tag, group)
            end
            -- "@" marks the checked-out commit.
            if entry.graph:find("@", 1, true) then
                mark(row, parts.rev, "HgdiffLogCurrent")
                mark(row, parts.message, "HgdiffLogCurrent")
            end
        else
            table.insert(lines, blank .. entry.text)
            mark_graph(#lines, #blank, lanes:connector(entry.text))
        end
    end

    -- A full page means there may be older commits to load.
    if commits >= limit then
        table.insert(lines, "")
        table.insert(lines, M.MORE_LABEL)
        rows[#lines] = { more = true }
    end

    return lines, rows, marks
end

return M
