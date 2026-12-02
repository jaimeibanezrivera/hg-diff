-- Entry point. Owns the session state and wires the panes together.
local hg = require("hg-diff.hg")
local layout = require("hg-diff.layout")
local buffers = require("hg-diff.buffers")
local log_view = require("hg-diff.views.log")
local files_view = require("hg-diff.views.files")
local diff_view = require("hg-diff.views.diff")
local message_view = require("hg-diff.views.message")
local config = require("hg-diff.config")

local M = {}

M.setup = config.setup

local session = nil
local augroup = vim.api.nvim_create_augroup("hg_diff_session", { clear = true })

local function is_open()
    return session ~= nil and vim.api.nvim_tabpage_is_valid(session.tab)
end

-- Tab moves focus to the next pane: files -> commits -> before -> after -> message -> files.
local function cycle_focus(current_win)
    local order = {
        session.wins.files,
        session.wins.log,
        session.wins.diff_old,
        session.wins.diff,
        session.wins.message,
    }
    for i, win in ipairs(order) do
        if win == current_win then
            vim.api.nvim_set_current_win(order[i % #order + 1])
            return
        end
    end
end

local function map_common_keys(buf)
    vim.keymap.set("n", "q", M.close, { buffer = buf, desc = "Close hg-diff" })
    vim.keymap.set("n", "<Tab>", function()
        cycle_focus(vim.api.nvim_get_current_win())
    end, { buffer = buf, desc = "Next hg-diff pane" })
end

local actions = {}

function actions.select_source(source)
    session.source = source.rev and { rev = source.rev } or {}
    session.selected_path = nil
    diff_view.show_message(session, "Loading...")
    files_view.render(session)
    message_view.render(session)
end

-- row is a files pane row: { file, status, from }. opts.auto marks a selection the plugin
-- made itself (after loading the file list), which keeps what is already shown.
function actions.select_file(row, opts)
    session.selected_path = row.file
    diff_view.show_file(session, row, opts)
end

function actions.show_message(text)
    diff_view.show_message(session, text)
end

local function map_pane_keys()
    vim.keymap.set("n", "<CR>", function()
        log_view.select(session)
    end, { buffer = session.bufs.log, desc = "hg-diff: select commit" })

    vim.keymap.set("n", "<CR>", function()
        files_view.select(session)
    end, { buffer = session.bufs.files, desc = "hg-diff: show file diff / fold directory" })

    vim.keymap.set("n", "R", function()
        M.refresh()
    end, { buffer = session.bufs.files, desc = "hg-diff: refresh" })

    vim.keymap.set("n", "u", function()
        session.show_untracked = not session.show_untracked
        files_view.render(session)
    end, { buffer = session.bufs.files, desc = "hg-diff: toggle untracked files" })
end

local function create_session(root)
    local bufs = {
        log = buffers.scratch("hg-diff-log", "log"),
        files = buffers.scratch("hg-diff-files", "files"),
        diff_old = buffers.scratch("hg-diff-diff", "diff_old"),
        diff = buffers.scratch("hg-diff-diff", "diff"),
        message = buffers.scratch("hg-diff-message", "message"),
    }
    local wins, err = layout.create(bufs)
    if not wins then
        for _, buf in pairs(bufs) do
            if vim.api.nvim_buf_is_valid(buf) then
                vim.api.nvim_buf_delete(buf, { force = true })
            end
        end
        vim.notify("hg-diff: the window is too small to open (" .. err .. ")", vim.log.levels.ERROR)
        return false
    end

    session = {
        root = root,
        tab = wins.tab,
        wins = wins,
        bufs = bufs,
        source = {},
        show_untracked = false,
        log_rows = {},
        log_colors = require("hg-diff.colors").new_state(),
        file_rows = {},
        files_data = {},
        file_stats = nil,
        collapsed = {},
        actions = actions,
    }

    for _, buf in pairs(bufs) do
        map_common_keys(buf)
    end
    map_pane_keys()

    -- The log and the files pane lay their text out for their width, so redraw on a resize.
    vim.api.nvim_create_autocmd("WinResized", {
        group = augroup,
        callback = function()
            if not session then
                return
            end
            local resized = vim.v.event.windows or {}
            if vim.tbl_contains(resized, session.wins.files) then
                files_view.draw(session)
            end
            if vim.tbl_contains(resized, session.wins.log) then
                log_view.draw(session)
            end
        end,
    })

    -- Closing any one of the windows closes hg-diff as a whole: without one of them it would be
    -- a broken layout that later answers could not be drawn in.
    vim.api.nvim_create_autocmd("WinClosed", {
        group = augroup,
        callback = function(args)
            if not session then
                return
            end
            local closed = tonumber(args.match)
            for _, name in ipairs({ "files", "log", "diff_old", "diff", "message" }) do
                if session.wins[name] == closed then
                    vim.schedule(M.close)
                    return
                end
            end
        end,
    })

    -- The tab can be closed in ways other than q (:tabclose, :q on the last window, ...),
    -- and the global options hg-diff changed must be restored whichever way it happens.
    vim.api.nvim_create_autocmd("TabClosed", {
        group = augroup,
        callback = function()
            if session and not vim.api.nvim_tabpage_is_valid(session.tab) then
                M.close()
            end
        end,
    })

    return true
end

-- Repository of the current file, or of the working directory when the file is not in one.
local function find_root()
    -- Only a normal file buffer has a path worth looking at: terminals, oil://, fugitive://
    -- and similar buffers have names that are not paths (vim.fs would raise on them).
    if not vim.uv.cwd() then
        return nil,
            "the current directory no longer exists (it was deleted or moved): `:cd` somewhere valid"
    end
    local buf = vim.api.nvim_get_current_buf()
    local name = vim.api.nvim_buf_get_name(buf)
    if name ~= "" and vim.bo[buf].buftype == "" and not name:match("^%a[%w+.-]*://") then
        local ok, dir = pcall(vim.fs.dirname, name)
        if ok and dir and vim.fn.isdirectory(dir) == 1 then
            local root = hg.root(dir)
            if root then
                return root
            end
        end
    end
    if not vim.uv.cwd() then
        return nil,
            "the current directory no longer exists (it was deleted or moved): `:cd` somewhere valid"
    end
    return hg.root(vim.fn.getcwd())
end

-- Reloads everything: the log, the file list and the diff, e.g. after the working copy changed.
function M.refresh()
    if not is_open() then
        return
    end
    session.shown_key = nil
    log_view.render(session)
    files_view.render(session)
    message_view.render(session)
end

function M.open()
    if session and not is_open() then
        M.close()
    end
    if is_open() then
        vim.api.nvim_set_current_tabpage(session.tab)
        return
    end

    if not hg.is_available() then
        vim.notify("hg-diff: the hg executable was not found in PATH", vim.log.levels.ERROR)
        return
    end

    local root, problem = find_root()
    if not root then
        vim.notify(
            "hg-diff: " .. (problem or "not inside a Mercurial repository"),
            vim.log.levels.WARN
        )
        return
    end

    if not create_session(root) then
        return
    end
    log_view.render(session)
    files_view.render(session)
    message_view.render(session)
    vim.api.nvim_set_current_win(session.wins.files)
end

-- The single teardown path: also reached from TabClosed, so it must cope with the tab
-- already being gone. Marking the session closed makes answers still on their way be dropped.
function M.close()
    local closing = session
    session = nil
    vim.api.nvim_clear_autocmds({ group = augroup })
    if closing then
        closing.closed = true
        layout.close(closing.tab)
    end
end

-- Opens hg-diff, or closes it when already inside its tab.
function M.toggle()
    if is_open() and vim.api.nvim_get_current_tabpage() == session.tab then
        M.close()
    else
        M.open()
    end
end

return M
