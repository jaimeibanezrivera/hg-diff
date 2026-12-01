-- Bottom-left pane: the Mercurial graph log, loaded one page at a time.
-- Enter selects a commit (or the working copy) and shows it in the diff pane.
-- Enter on the footer line loads the next page of older commits.
-- What the pane shows is worked out in hgdiff.log_format; this file fetches and applies it.
local hg = require("hgdiff.hg")
local buffers = require("hgdiff.buffers")
local colors = require("hgdiff.colors")
local log_format = require("hgdiff.log_format")

local M = {}

local NAMESPACE = vim.api.nvim_create_namespace("hgdiff_log")

-- Each render gets a number; answers to older requests are ignored.
local latest_request = 0

local function width_of(win)
    return vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_width(win) or 40
end

function M.render(session)
    latest_request = latest_request + 1
    local request = latest_request
    colors.define()
    session.log_limit = session.log_limit or log_format.PAGE_SIZE
    local win = session.wins.log
    -- Keep the cursor where it was: the old lines stay visible until the new page arrives.
    local cursor = vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_cursor(win) or { 1, 0 }

    hg.log(session.root, session.log_limit, function(entries, err)
        if session.closed or request ~= latest_request then
            return
        end
        if not entries then
            vim.notify("hgdiff: " .. err, vim.log.levels.ERROR)
            return
        end

        local lines, rows, marks =
            log_format.build(entries, width_of(win), session.log_colors, session.log_limit)
        session.log_rows = rows
        buffers.set_marked_lines(session.bufs.log, NAMESPACE, lines, marks)

        if vim.api.nvim_win_is_valid(win) then
            pcall(vim.api.nvim_win_set_cursor, win, cursor)
        end
    end)
end

-- Fetches the next page of older commits.
local function load_more(session)
    session.log_limit = (session.log_limit or log_format.PAGE_SIZE) + log_format.PAGE_SIZE
    M.render(session)
end

-- Enter on a log line: select that source (files and full diff).
-- Enter on the footer line: load the next page of older commits.
function M.select(session)
    local row = session.log_rows[vim.api.nvim_win_get_cursor(0)[1]]
    if not row then
        return
    end
    if row.more then
        return load_more(session)
    end
    session.actions.select_source(row)
end

return M
