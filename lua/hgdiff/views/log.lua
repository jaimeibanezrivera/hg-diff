-- Bottom-left pane: the Mercurial graph log, loaded one page at a time.
-- Enter selects a commit (or the working copy) and shows it in the diff pane.
-- Enter on the footer line loads the next page of older commits.
local hg = require("hgdiff.hg")
local buffers = require("hgdiff.buffers")

local M = {}

local WORKING_LABEL = "@  Working copy"
-- Gap between the left-hand columns (revision, author) and the graph.
local GAP = "  "
local MAX_AUTHOR_WIDTH = 12
local PAGE_SIZE = 50
local MORE_LABEL = "[Enter: load 50 older commits]"
local TOPIC_NAMESPACE = vim.api.nvim_create_namespace("hgdiff_log_topics")

-- Shortens text to fit the pane width, ending with "…" when it is cut.
local function fit(text, width)
    if vim.fn.strdisplaywidth(text) <= width then
        return text
    end
    return vim.fn.strcharpart(text, 0, math.max(width - 1, 0)) .. "…"
end

-- "731603  jaime    o  message ........ [topic]", with the topic kept on the right.
-- Revision and author sit in fixed-width columns on the left, before the graph.
-- Returns the line and the byte column where the topic starts (nil without a topic).
local function format_commit(entry, width, cols)
    local author = fit(entry.author, cols.author)
    -- %-Ns pads by bytes, so pad by display width instead.
    author = author .. string.rep(" ", cols.author - vim.fn.strdisplaywidth(author))
    local left = string.format(
        "%-" .. cols.rev .. "s%s%s%s%s%s", entry.rev, GAP, author, GAP, entry.graph, entry.desc
    )
    if entry.topic == "" then
        return fit(left, width), nil
    end

    local tag = "[" .. entry.topic .. "]"
    left = fit(left, width - vim.fn.strdisplaywidth(tag) - 1)
    local gap = math.max(width - vim.fn.strdisplaywidth(left) - vim.fn.strdisplaywidth(tag), 1)
    return left .. string.rep(" ", gap) .. tag, #left + gap
end

local function width_of(win)
    return vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_width(win) or 40
end

function M.render(session)
    session.log_limit = session.log_limit or PAGE_SIZE
    local win = session.wins.log
    local width = width_of(win)
    -- Keep the cursor where it was: the old lines stay visible until the new page arrives.
    local cursor = vim.api.nvim_win_get_cursor(win)

    hg.log(session.root, session.log_limit, function(entries, err)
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
        local topics = {}
        local commits = 0

        for _, entry in ipairs(entries) do
            if entry.rev then
                local line, topic_col = format_commit(entry, width, cols)
                table.insert(lines, line)
                rows[#lines] = { rev = entry.rev }
                commits = commits + 1
                if topic_col then
                    table.insert(topics, { row = #lines - 1, col = topic_col })
                end
            else
                table.insert(lines, blank .. entry.text)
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

        vim.api.nvim_buf_clear_namespace(buf, TOPIC_NAMESPACE, 0, -1)
        for _, topic in ipairs(topics) do
            vim.api.nvim_buf_add_highlight(buf, TOPIC_NAMESPACE, "Special", topic.row, topic.col, -1)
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
