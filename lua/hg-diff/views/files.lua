-- Top-left pane: files changed in the selected source (working copy or a revision),
-- shown as a directory tree. Enter on a directory folds it, Enter on a file shows its diff.
local hg = require("hg-diff.hg")
local buffers = require("hg-diff.buffers")
local layout = require("hg-diff.layout")
local icons = require("hg-diff.icons")
local tree = require("hg-diff.tree")
local text_util = require("hg-diff.text")

local M = {}

local NAMESPACE = vim.api.nvim_create_namespace("hg_diff_files")

-- Each render gets a number; answers to older requests are ignored.
local latest_request = 0

local STATUS_HIGHLIGHTS = {
    M = "HgDiffStatusModified",
    A = "HgDiffStatusAdded",
    R = "HgDiffStatusRemoved",
    ["!"] = "HgDiffStatusMissing",
    ["?"] = "HgDiffStatusUntracked",
}

local function define_highlights()
    local links = {
        HgDiffStatusModified = "Changed",
        HgDiffStatusAdded = "Added",
        HgDiffStatusRemoved = "Removed",
        HgDiffStatusMissing = "WarningMsg",
        HgDiffStatusUntracked = "Comment",
        HgDiffDirectory = "Directory",
        HgDiffFileIcon = "Normal",
        HgDiffDiffAdded = "Added",
        HgDiffDiffRemoved = "Removed",
        HgDiffDiffBinary = "Comment",
    }
    for group, target in pairs(links) do
        vim.api.nvim_set_hl(0, group, { link = target, default = true })
    end
end

-- The winbar title: what is shown and how many tracked files it has.
function M.title(source, show_untracked, files)
    local tracked = 0
    for _, file in ipairs(files) do
        if file.status ~= "?" then
            tracked = tracked + 1
        end
    end

    local text = (source.rev and ("Commit " .. source.rev) or "Working copy")
        .. " ("
        .. tracked
        .. ")"
    if not source.rev then
        if not show_untracked then
            text = text .. " · u: show untracked"
        elseif #files > tracked then
            text = text .. " · " .. (#files - tracked) .. " untracked"
        end
    end
    return text
end

-- Added and removed lines summed for every directory that holds changed files.
local function directory_totals(stats)
    local totals = {}
    for path, stat in pairs(stats) do
        if not stat.binary then
            local dir = path:match("^(.*)/[^/]*$")
            while dir do
                local total = totals[dir] or { added = 0, removed = 0 }
                total.added = total.added + stat.added
                total.removed = total.removed + stat.removed
                totals[dir] = total
                dir = dir:match("^(.*)/[^/]*$")
            end
        end
    end
    return totals
end

-- "+12 -3" as coloured parts, "bin" for a binary file, nil when there is nothing to show.
local function stat_parts(stat)
    if not stat then
        return nil
    end
    if stat.binary then
        return { { "bin", "HgDiffDiffBinary" } }
    end
    local parts = {}
    if stat.added > 0 then
        table.insert(parts, { "+" .. stat.added, "HgDiffDiffAdded" })
    end
    if stat.removed > 0 then
        if #parts > 0 then
            table.insert(parts, { " " })
        end
        table.insert(parts, { "-" .. stat.removed, "HgDiffDiffRemoved" })
    end
    return #parts > 0 and parts or nil
end

-- Turns a list of { status, path } into what the pane shows:
--   lines   the text of each line
--   rows    what Enter does on each line: { dir = path } or { file = path, status, from }
--   marks   { row, from, to, group } ranges to colour
-- `collapsed` is a set of directory paths that are folded. `stats` (optional) holds the added
-- and removed lines per file from hg.diff_stats; with a `width` they are shown right-aligned,
-- and directories show the totals of what they contain.
function M.build(files, collapsed, stats, width)
    local lines, rows, marks = {}, {}, {}
    local totals = stats and directory_totals(stats) or {}

    -- parts is a list of { text, highlight_group }; right is the same, kept at the right edge.
    local function add_line(parts, row, right)
        local lnum = #lines + 1
        local text = ""
        local first_mark = #marks + 1
        for _, part in ipairs(parts) do
            if part[2] and part[1] ~= "" then
                table.insert(marks, { lnum, #text, #text + #part[1], part[2] })
            end
            text = text .. part[1]
        end

        if right and width then
            local right_width = 0
            for _, part in ipairs(right) do
                right_width = right_width + vim.fn.strdisplaywidth(part[1])
            end
            -- A long name gives way to the numbers; colours stay inside what is left of it.
            local fitted = text_util.fit(text, width - right_width - 1)
            for i = first_mark, #marks do
                marks[i][3] = math.min(marks[i][3], #fitted)
            end
            text = fitted
                .. string.rep(
                    " ",
                    math.max(width - vim.fn.strdisplaywidth(fitted) - right_width, 1)
                )
            for _, part in ipairs(right) do
                if part[2] then
                    table.insert(marks, { lnum, #text, #text + #part[1], part[2] })
                end
                text = text .. part[1]
            end
        end

        lines[lnum] = text
        rows[lnum] = row
    end

    -- Every line starts with a two-column status gutter, so names stay aligned.
    for _, node in ipairs(tree.nodes(files, collapsed)) do
        local indent = string.rep("  ", node.depth)
        if node.kind == "dir" then
            local icon, icon_hl = icons.directory(not node.collapsed)
            add_line({
                { "  " .. indent },
                { icon .. " ", icon_hl },
                { node.name .. "/", "HgDiffDirectory" },
            }, { dir = node.path }, stat_parts(totals[node.path]))
        else
            local parts = {
                { node.status, STATUS_HIGHLIGHTS[node.status] },
                { " " .. indent },
            }
            local icon, icon_hl = icons.file(node.name)
            if icon then
                table.insert(parts, { icon .. " ", icon_hl })
            end
            table.insert(
                parts,
                { node.name, node.status == "?" and "HgDiffStatusUntracked" or nil }
            )
            add_line(
                parts,
                { file = node.path, status = node.status, from = node.from },
                stats and stat_parts(stats[node.path]) or nil
            )
        end
    end

    if #lines == 0 then
        lines = { "No changes" }
    end
    return lines, rows, marks
end

-- Draws the tree from session.files_data. Needs no hg call, so folding is instant.
function M.draw(session)
    local buf = session.bufs.files
    if session.closed or not vim.api.nvim_buf_is_valid(buf) then
        return
    end
    icons.refresh()

    local win = session.wins.files
    local width = vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_width(win) or nil
    local lines, rows, marks =
        M.build(session.files_data, session.collapsed, session.file_stats, width)

    local cursor = vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_cursor(win) or nil

    session.file_rows = rows
    buffers.set_marked_lines(buf, NAMESPACE, lines, marks)
    layout.set_title("files", M.title(session.source, session.show_untracked, session.files_data))

    if cursor then
        vim.api.nvim_win_set_cursor(win, { math.min(cursor[1], #lines), cursor[2] })
    end
end

-- The file to show once the list is loaded: the one that was selected before if it is still
-- there, otherwise the first one.
local function default_row(session)
    local lnums = vim.tbl_keys(session.file_rows)
    table.sort(lnums)
    local first
    for _, lnum in ipairs(lnums) do
        local row = session.file_rows[lnum]
        if row.file then
            first = first or row
            if row.file == session.selected_path then
                return row
            end
        end
    end
    return first
end

function M.render(session)
    latest_request = latest_request + 1
    local request = latest_request
    define_highlights()
    session.file_rows = {}
    session.file_stats = nil
    buffers.set_lines(session.bufs.files, { "Loading..." })

    local source = session.source
    local files_ready = false
    local function done(files, err)
        if session.closed or request ~= latest_request then
            return
        end
        if not files then
            vim.notify("hg-diff: " .. err, vim.log.levels.ERROR)
            return
        end
        session.files_data = files
        files_ready = true
        M.draw(session)

        local row = default_row(session)
        if row then
            session.actions.select_file(row, { auto = true })
        else
            session.actions.show_message("No changes")
        end
    end

    -- The line counts arrive separately and may come before or after the file list. Without
    -- them the tree is still complete, so a failure is not worth an error message.
    hg.diff_stats(session.root, source, function(stats)
        if session.closed or request ~= latest_request or not stats then
            return
        end
        session.file_stats = stats
        if files_ready then
            M.draw(session)
        end
    end)

    if source.rev then
        hg.commit_files(session.root, source.rev, done)
    else
        hg.working_files(session.root, session.show_untracked, done)
    end
end

-- <CR> on a directory line folds or unfolds it; on a file line it shows that file's diff.
function M.select(session)
    local row = session.file_rows[vim.api.nvim_win_get_cursor(0)[1]]
    if not row then
        return
    end
    if row.dir then
        session.collapsed[row.dir] = not session.collapsed[row.dir] or nil
        M.draw(session)
    else
        session.actions.select_file(row)
    end
end

return M
