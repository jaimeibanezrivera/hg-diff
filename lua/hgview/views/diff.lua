-- Right pane: the diff for the selected source. Limited to one file when path is given.
local hg = require("hgview.hg")
local buffers = require("hgview.buffers")

local M = {}

-- Commit header (node, author, date, message) shown above a full-commit diff, like lazygit.
local function commit_header(session)
    local details, err = hg.commit_details(session.root, session.source.rev)
    if not details then
        return { "(could not load commit details: " .. err .. ")", "" }
    end
    table.insert(details, "")
    return details
end

function M.render(session, path)
    local out, err = hg.diff(session.root, session.source, path)
    if not out then
        vim.notify("hgview: " .. err, vim.log.levels.ERROR)
        return
    end

    local lines = {}
    if session.source.rev and not path then
        lines = commit_header(session)
    end

    local body = vim.split(out, "\n", { plain = true })
    if out == "" then
        body = { path and ("No changes for " .. path) or "No changes" }
    end
    vim.list_extend(lines, body)

    buffers.set_lines(session.bufs.diff, lines)
    vim.bo[session.bufs.diff].filetype = "diff"
end

return M
