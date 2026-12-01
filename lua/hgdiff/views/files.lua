-- Top-left pane: files changed in the selected source (working copy or a revision),
-- shown as a directory tree. Enter on a directory folds it, Enter on a file shows its diff.
local hg = require("hgdiff.hg")
local buffers = require("hgdiff.buffers")
local layout = require("hgdiff.layout")
local icons = require("hgdiff.icons")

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

-- Builds { name, path, dirs = { [name] = dir }, files = { { name, path, status } } }.
local function build_tree(files)
    local function new_dir(name, path)
        return { name = name, path = path, dirs = {}, files = {} }
    end

    local root = new_dir("", "")
    for _, file in ipairs(files) do
        local parts = vim.split(file.path, "/", { plain = true })
        local node, dir_path = root, nil
        for i = 1, #parts - 1 do
            dir_path = dir_path and (dir_path .. "/" .. parts[i]) or parts[i]
            node.dirs[parts[i]] = node.dirs[parts[i]] or new_dir(parts[i], dir_path)
            node = node.dirs[parts[i]]
        end
        table.insert(node.files, { name = parts[#parts], path = file.path, status = file.status })
    end
    return root
end

-- Folds chains of directories that only contain one directory: src/ui/ instead of src/, ui/.
local function compact(dir)
    while #dir.files == 0 and vim.tbl_count(dir.dirs) == 1 do
        local _, child = next(dir.dirs)
        dir.name = dir.name .. "/" .. child.name
        dir.path = child.path
        dir.dirs, dir.files = child.dirs, child.files
    end
end

local function by_name(a, b)
    return a.name:lower() < b.name:lower()
end

local function title(session, files)
    local source = session.source
    local tracked = 0
    for _, file in ipairs(files) do
        if file.status ~= "?" then
            tracked = tracked + 1
        end
    end

    local text = (source.rev and ("Commit " .. source.rev) or "Working copy") .. " (" .. tracked .. ")"
    if not source.rev then
        if not session.show_untracked then
            text = text .. " · u: show untracked"
        elseif #files > tracked then
            text = text .. " · " .. (#files - tracked) .. " untracked"
        end
    end
    return text
end

-- Draws the tree from session.files_data. Needs no hg call, so folding is instant.
function M.draw(session)
    local buf = session.bufs.files
    if session.closed or not vim.api.nvim_buf_is_valid(buf) then
        return
    end
    icons.refresh()
    local files = session.files_data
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
    local function emit(node, depth)
        local indent = string.rep("  ", depth)

        local dirs = vim.tbl_values(node.dirs)
        for _, dir in ipairs(dirs) do
            compact(dir)
        end
        table.sort(dirs, by_name)
        for _, dir in ipairs(dirs) do
            local collapsed = session.collapsed[dir.path]
            local icon, icon_hl = icons.directory(not collapsed)
            add_line({
                { "  " .. indent },
                { icon .. " ", icon_hl },
                { dir.name .. "/", "HgdiffDirectory" },
            }, { dir = dir.path })
            if not collapsed then
                emit(dir, depth + 1)
            end
        end

        table.sort(node.files, by_name)
        for _, file in ipairs(node.files) do
            local parts = {
                { file.status, STATUS_HIGHLIGHTS[file.status] },
                { " " .. indent },
            }
            local icon, icon_hl = icons.file(file.name)
            if icon then
                table.insert(parts, { icon .. " ", icon_hl })
            end
            table.insert(parts, { file.name, file.status == "?" and "HgdiffStatusUntracked" or nil })
            add_line(parts, { file = file.path })
        end
    end

    emit(build_tree(files), 0)
    if #lines == 0 then
        lines = { "No changes" }
    end

    local win = session.wins.files
    local cursor = vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_cursor(win) or nil

    session.file_rows = rows
    buffers.set_lines(buf, lines)
    vim.api.nvim_buf_clear_namespace(buf, NAMESPACE, 0, -1)
    for _, mark in ipairs(marks) do
        vim.api.nvim_buf_set_extmark(buf, NAMESPACE, mark[1] - 1, mark[2], {
            end_col = mark[3],
            hl_group = mark[4],
        })
    end
    layout.set_title("files", title(session, files))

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
