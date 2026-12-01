-- Right pane: the diff for the selected source. Limited to one file when path is given.
local hg = require("hgdiff.hg")
local buffers = require("hgdiff.buffers")

local M = {}

-- Each render gets a number; answers to older requests are ignored.
local latest_request = 0

local function show(session, lines)
    buffers.set_lines(session.bufs.diff, lines)
    vim.bo[session.bufs.diff].syntax = "diff"
end

function M.render(session, path)
    latest_request = latest_request + 1
    local request = latest_request
    buffers.set_lines(session.bufs.diff, { "Loading..." })

    hg.diff(session.root, session.source, path, function(out, err)
        if session.closed or request ~= latest_request then
            return
        end
        if not out then
            vim.notify("hgdiff: " .. err, vim.log.levels.ERROR)
            return
        end

        local body = vim.split(out, "\n", { plain = true })
        if out == "" then
            body = { path and ("No changes for " .. path) or "No changes" }
        end

        show(session, body)
    end)
end

return M
