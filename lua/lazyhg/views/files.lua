-- Top-left pane: files changed in the selected source (working copy or a revision).
local hg = require("lazyhg.hg")
local buffers = require("lazyhg.buffers")

local M = {}

-- Each render gets a number; answers to older requests are ignored.
local latest_request = 0

local function title(source)
    if source.rev then
        return "Commit " .. source.rev
    end
    return "Working copy"
end

local function build_lines(source, files, show_untracked)
    local lines = {}
    -- rows[i] is the file path shown on line i (nil for headers and placeholders).
    local rows = {}

    local function add_file(file)
        table.insert(lines, string.format("%s %s", file.status, file.path))
        rows[#lines] = file.path
    end

    local tracked, untracked = {}, {}
    for _, file in ipairs(files) do
        if file.status == "?" then
            table.insert(untracked, file)
        else
            table.insert(tracked, file)
        end
    end

    table.insert(lines, title(source) .. " (" .. #tracked .. ")")
    for _, file in ipairs(tracked) do
        add_file(file)
    end

    -- Untracked files go at the bottom. They are only fetched when shown.
    if not source.rev then
        if show_untracked then
            for _, file in ipairs(untracked) do
                add_file(file)
            end
        else
            table.insert(lines, "[untracked hidden, u to show]")
        end
    end

    return lines, rows
end

function M.render(session)
    latest_request = latest_request + 1
    local request = latest_request
    buffers.set_lines(session.bufs.files, { "Loading..." })

    local source = session.source
    local function done(files, err)
        if request ~= latest_request then
            return
        end
        if not files then
            vim.notify("lazyhg: " .. err, vim.log.levels.ERROR)
            return
        end

        local lines, rows = build_lines(source, files, session.show_untracked)
        session.file_rows = rows
        buffers.set_lines(session.bufs.files, lines)
    end

    if source.rev then
        hg.commit_files(session.root, source.rev, done)
    else
        hg.working_files(session.root, session.show_untracked, done)
    end
end

-- <CR> on a file line: show its diff.
function M.select(session)
    local path = session.file_rows[vim.api.nvim_win_get_cursor(0)[1]]
    if path then
        session.actions.select_file(path)
    end
end

return M
