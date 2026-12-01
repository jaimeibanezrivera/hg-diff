-- Top-left pane: files changed in the selected source (working copy or a revision),
-- shown as a directory tree. Enter on a directory folds it, Enter on a file shows its diff.
local hg = require("hgdiff.hg")
local buffers = require("hgdiff.buffers")
local layout = require("hgdiff.layout")
local icons = require("hgdiff.icons")
local tree = require("hgdiff.tree")

local M = {}

local NAMESPACE = vim.api.nvim_create_namespace("hgdiff_files")

-- Each render gets a number; answers to older requests are ignored.
local latest_request = 0

local STATUS_HIGHLIGHTS = {
    M = "HgdiffStatusModified",
    A = "HgdiffStatusAdded",
    R = "HgdiffStatusRemoved",
    ["!"] = "HgdiffStatusMissing",
    ["?"] = "HgdiffStatusUntracked",
}

local function define_highlights()
    local links = {
        HgdiffStatusModified = "Changed",
        HgdiffStatusAdded = "Added",
        HgdiffStatusRemoved = "Removed",
        HgdiffStatusMissing = "WarningMsg",
        HgdiffStatusUntracked = "Comment",
        HgdiffDirectory = "Directory",
        HgdiffFileIcon = "Normal",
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

    local text = (source.rev and ("Commit " .. source.rev) or "Working copy") .. " (" .. tracked .. ")"
    if not source.rev then
        if not show_untracked then
            text = text .. " · u: show untracked"
        elseif #files > tracked then
            text = text .. " · " .. (#files - tracked) .. " untracked"
        end
    end
    return text
end

-- Turns a list of { status, path } into what the pane shows:
--   lines   the text of each line
--   rows    what Enter does on each line: { dir = path } or { file = path }
--   marks   { row, from, to, group } ranges to colour
-- `collapsed` is a set of directory paths that are folded.
function M.build(files, collapsed)
    local lines, rows, marks = {}, {}, {}

    -- parts is a list of { text, highlight_group }.
    local function add_line(parts, row)
        local lnum = #lines + 1
        local text = ""
        for _, part in ipairs(parts) do
            if part[2] and part[1] ~= "" then
                table.insert(marks, { lnum, #text, #text + #part[1], part[2] })
            end
            text = text .. part[1]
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
                { node.name .. "/", "HgdiffDirectory" },
            }, { dir = node.path })
        else
            local parts = {
                { node.status, STATUS_HIGHLIGHTS[node.status] },
                { " " .. indent },
            }
            local icon, icon_hl = icons.file(node.name)
            if icon then
                table.insert(parts, { icon .. " ", icon_hl })
            end
            table.insert(parts, { node.name, node.status == "?" and "HgdiffStatusUntracked" or nil })
            add_line(parts, { file = node.path })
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

    local lines, rows, marks = M.build(session.files_data, session.collapsed)

    local win = session.wins.files
    local cursor = vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_cursor(win) or nil

    session.file_rows = rows
    buffers.set_marked_lines(buf, NAMESPACE, lines, marks)
    layout.set_title("files", M.title(session.source, session.show_untracked, session.files_data))

    if cursor then
        vim.api.nvim_win_set_cursor(win, { math.min(cursor[1], #lines), cursor[2] })
    end
end

function M.render(session)
    latest_request = latest_request + 1
    local request = latest_request
    define_highlights()
    session.file_rows = {}
    buffers.set_lines(session.bufs.files, { "Loading..." })

    local source = session.source
    local function done(files, err)
        if session.closed or request ~= latest_request then
            return
        end
        if not files then
            vim.notify("hgdiff: " .. err, vim.log.levels.ERROR)
            return
        end
        session.files_data = files
        M.draw(session)
    end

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
        session.actions.select_file(row.file)
    end
end

return M
