-- Bottom-right pane: the selected commit's hash, author, date and message.
-- Empty for the working copy, which has no commit message yet.
local hg = require("hg-diff.hg")
local buffers = require("hg-diff.buffers")

local M = {}

-- Each render gets a number; answers to older requests are ignored.
local latest_request = 0

local function format(details)
    local lines = { string.format("%s  %s  %s", details.node, details.author, details.date), "" }
    return vim.list_extend(lines, vim.split(details.desc, "\n", { plain = true }))
end

function M.render(session)
    latest_request = latest_request + 1
    local request = latest_request
    local buf = session.bufs.message

    local rev = session.source.rev
    if not rev then
        buffers.set_lines(buf, { "Working copy: no commit message" })
        return
    end

    buffers.set_lines(buf, { "Loading..." })
    hg.commit_details(session.root, rev, function(details, err)
        if session.closed or request ~= latest_request then
            return
        end
        if not details then
            buffers.set_lines(buf, { "(could not load commit details: " .. err .. ")" })
            return
        end
        buffers.set_lines(buf, format(details))
    end)
end

return M
