-- Right pane: the diff for the selected source. Limited to one file when path is given.
local hg = require("lazyhg.hg")
local buffers = require("lazyhg.buffers")

local M = {}

-- Each render gets a number; answers to older requests are ignored.
local latest_request = 0

local function show(session, lines)
    buffers.set_lines(session.bufs.diff, lines)
    vim.bo[session.bufs.diff].syntax = "diff"
end

-- Commit header (node, author, date, message) shown above a full-commit diff, like lazygit.
local function with_blank(lines)
    return vim.list_extend(vim.list_extend({}, lines), { "" })
end

local function with_header(lines, header)
    return vim.list_extend(vim.list_extend({}, header), lines)
end

function M.render(session, path)
    latest_request = latest_request + 1
    local request = latest_request
    buffers.set_lines(session.bufs.diff, { "Loading..." })

    local source = session.source
    hg.diff(session.root, source, path, function(out, err)
        if request ~= latest_request then
            return
        end
        if not out then
            vim.notify("lazyhg: " .. err, vim.log.levels.ERROR)
            return
        end

        local body = vim.split(out, "\n", { plain = true })
        if out == "" then
            body = { path and ("No changes for " .. path) or "No changes" }
        end

        if not (source.rev and not path) then
            return show(session, body)
        end

        hg.commit_details(session.root, source.rev, function(details, details_err)
            if request ~= latest_request then
                return
            end
            local header = details or { "(could not load commit details: " .. details_err .. ")" }
            show(session, with_header(body, with_blank(header)))
        end)
    end)
end

return M
