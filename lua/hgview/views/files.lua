-- Top-left pane: files changed in the selected source (working copy or a revision).
local hg = require("hgview.hg")
local buffers = require("hgview.buffers")

local M = {}

local function title(source)
    if source.rev then
        return "Commit " .. source.rev
    end
    return "Working copy"
end

function M.render(session)
    local files, err
    if session.source.rev then
        files, err = hg.commit_files(session.root, session.source.rev)
    else
        files, err = hg.working_files(session.root)
    end

    if not files then
        vim.notify("hgview: " .. err, vim.log.levels.ERROR)
        return
    end

    -- Tracked changes first; untracked files go at the bottom.
    local tracked, untracked = {}, {}
    for _, file in ipairs(files) do
        if file.status == "?" then
            table.insert(untracked, file)
        else
            table.insert(tracked, file)
        end
    end

    local lines = { title(session.source) .. " (" .. #tracked .. ")" }
    -- rows[i] is the file path shown on line i (nil for headers and placeholders).
    local rows = {}

    local function add_file(file)
        table.insert(lines, string.format("%s %s", file.status, file.path))
        rows[#lines] = file.path
    end

    for _, file in ipairs(tracked) do
        add_file(file)
    end

    if #untracked > 0 then
        if session.show_untracked then
            for _, file in ipairs(untracked) do
                add_file(file)
            end
        else
            table.insert(lines, string.format("[%d untracked hidden, u to show]", #untracked))
        end
    end

    session.file_rows = rows
    buffers.set_lines(session.bufs.files, lines)
end

-- <CR> on a file line: show its diff.
function M.select(session)
    local path = session.file_rows[vim.api.nvim_win_get_cursor(0)[1]]
    if path then
        session.actions.select_file(path)
    end
end

return M
