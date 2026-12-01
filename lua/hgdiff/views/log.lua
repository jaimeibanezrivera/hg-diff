-- Bottom-left pane: the Mercurial graph log, loaded one page at a time.
-- Enter selects a commit (or the working copy) and shows it in the diff pane.
-- Enter on the footer line loads the next page of older commits.
local hg = require("hgdiff.hg")
local buffers = require("hgdiff.buffers")
local colors = require("hgdiff.colors")
local graph = require("hgdiff.graph")

local M = {}

local WORKING_LABEL = "@  Working copy"
-- Gap between the left-hand columns (revision, author) and the graph.
local GAP = "  "
local MAX_AUTHOR_WIDTH = 12
local PAGE_SIZE = 50
local MORE_LABEL = "[Enter: load 50 older commits]"
local NAMESPACE = vim.api.nvim_create_namespace("hgdiff_log")

-- Each render gets a number; answers to older requests are ignored.
local latest_request = 0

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

-- "731603  jaime    o  message ........ [topic]", with the topic kept on the right.
-- Revision and author sit in fixed-width columns on the left, before the graph.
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

local function width_of(win)
    return vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_width(win) or 40
end

function M.render(session)
    latest_request = latest_request + 1
    local request = latest_request
    colors.define()
    session.log_limit = session.log_limit or PAGE_SIZE
    local win = session.wins.log
    local width = width_of(win)
    -- Keep the cursor where it was: the old lines stay visible until the new page arrives.
    local cursor = vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_cursor(win) or { 1, 0 }

    hg.log(session.root, session.log_limit, function(entries, err)
        if session.closed or request ~= latest_request then
            return
        end
        if not entries then
            vim.notify("hgdiff: " .. err, vim.log.levels.ERROR)
            return
        end

        local cols = { rev = 0, author = 0 }
        for _, entry in ipairs(entries) do
            if entry.rev then
                cols.rev = math.max(cols.rev, #entry.rev)
                cols.author = math.min(math.max(cols.author, vim.fn.strdisplaywidth(entry.author)), MAX_AUTHOR_WIDTH)
            end
        end
        -- Lines without a commit are indented by the width of the left columns,
        -- which keeps the graph aligned.
        local blank = string.rep(" ", cols.rev + #GAP + cols.author + #GAP)

        local lines = { blank .. WORKING_LABEL }
        -- rows[i] tells what selecting line i means: { rev = ... }, { more = true }, or {} for the working copy.
        local rows = { [1] = {} }
        local commits = 0

        -- marks are { row, from, to, group } byte ranges to colour once the lines are set.
        local marks = {}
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

                local group = colors.for_commit(session.log_colors, entry)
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
        if commits >= session.log_limit then
            table.insert(lines, "")
            table.insert(lines, MORE_LABEL)
            rows[#lines] = { more = true }
        end

        session.log_rows = rows
        local buf = session.bufs.log
        buffers.set_lines(buf, lines)

        vim.api.nvim_buf_clear_namespace(buf, NAMESPACE, 0, -1)
        for _, m in ipairs(marks) do
            local row, from, to, group = m[1], m[2], m[3], m[4]
            to = math.min(to, #lines[row])
            if from < to then
                vim.api.nvim_buf_set_extmark(buf, NAMESPACE, row - 1, from, { end_col = to, hl_group = group })
            end
        end

        if vim.api.nvim_win_is_valid(win) then
            pcall(vim.api.nvim_win_set_cursor, win, cursor)
        end
    end)
end

-- Fetches the next page of older commits.
local function load_more(session)
    session.log_limit = (session.log_limit or PAGE_SIZE) + PAGE_SIZE
    M.render(session)
end

-- Enter on a log line: select that source (files and full diff).
-- Enter on the footer line: load the next page of older commits.
function M.select(session)
    local row = session.log_rows[vim.api.nvim_win_get_cursor(0)[1]]
    if not row then
        return
    end
    if row.more then
        return load_more(session)
    end
    session.actions.select_source(row)
end

return M
