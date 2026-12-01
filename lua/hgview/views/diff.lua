-- Right pane: the diff for the selected source, optionally limited to one file.
local hg = require("hgview.hg")
local buffers = require("hgview.buffers")

local M = {}

function M.render(session, path)
    local out, err = hg.diff(session.root, session.source, path)
    if not out then
        vim.notify("hgview: " .. err, vim.log.levels.ERROR)
        return
    end

    local lines = vim.split(out, "\n", { plain = true })
    if out == "" then
        lines = { "No changes" }
    end

    buffers.set_lines(session.bufs.diff, lines)
    vim.bo[session.bufs.diff].filetype = "diff"
end

return M
