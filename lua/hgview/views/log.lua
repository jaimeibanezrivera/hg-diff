-- Bottom-left pane: the Mercurial graph log.
-- Enter selects a commit (or the working copy) and shows it in the diff pane.
local hg = require("hgview.hg")
local buffers = require("hgview.buffers")

local M = {}

local WORKING_LABEL = "@  Working copy"
local LOG_LIMIT = 50

function M.render(session)
    local entries, err = hg.log(session.root, LOG_LIMIT)
    if not entries then
        vim.notify("hgview: " .. err, vim.log.levels.ERROR)
        return
    end

    local lines = { WORKING_LABEL }
    -- rows[i] tells what selecting line i means: { rev = ... } or {} for the working copy.
    local rows = { [1] = {} }

    for _, entry in ipairs(entries) do
        table.insert(lines, entry.text)
        if entry.rev then
            rows[#lines] = { rev = entry.rev }
        end
    end

    session.log_rows = rows
    buffers.set_lines(session.bufs.log, lines)
end

-- Enter on a log line: select that source (files and full diff).
function M.select(session)
    local row = session.log_rows[vim.api.nvim_win_get_cursor(0)[1]]
    if not row then
        return
    end
    session.actions.select_source(row)
end

return M
