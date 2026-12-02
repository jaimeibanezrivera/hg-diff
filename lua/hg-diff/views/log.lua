-- Bottom-left pane: the Mercurial graph log, loaded one page at a time.
-- Enter selects a commit (or the working copy) and shows it in the diff pane.
-- Enter on the footer line loads the next page of older commits.
-- What the pane shows is worked out in hg-diff.log_format; this file fetches and applies it.
local hg = require("hg-diff.hg")
local buffers = require("hg-diff.buffers")
local colors = require("hg-diff.colors")
local log_format = require("hg-diff.log_format")

local M = {}

local NAMESPACE = vim.api.nvim_create_namespace("hg_diff_log")

-- Each render gets a number; answers to older requests are ignored.
local latest_request = 0

local function width_of(win)
    return vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_width(win) or 40
end

-- Draws the log from the entries of the last fetch, for the pane's current width.
function M.draw(session)
    if session.closed or not session.log_entries then
        return
    end
    local win = session.wins.log
    local cursor = vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_cursor(win) or { 1, 0 }

    local lines, rows, marks =
        log_format.build(session.log_entries, width_of(win), session.log_colors, session.log_limit)
    session.log_rows = rows
    buffers.set_marked_lines(session.bufs.log, NAMESPACE, lines, marks)

    if vim.api.nvim_win_is_valid(win) then
        pcall(vim.api.nvim_win_set_cursor, win, cursor)
    end
end

function M.render(session)
    latest_request = latest_request + 1
    local request = latest_request
    colors.define()
    session.log_limit = session.log_limit or log_format.PAGE_SIZE

    hg.log(session.root, session.log_limit, function(entries, err)
        if session.closed or request ~= latest_request then
            return
        end
        if not entries then
            vim.notify("hg-diff: " .. err, vim.log.levels.ERROR)
            return
        end
        session.log_entries = entries
        M.draw(session)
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
