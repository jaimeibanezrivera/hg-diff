-- Entry point. Owns the session state and wires the panes together.
local hg = require("hgdiff.hg")
local layout = require("hgdiff.layout")
local buffers = require("hgdiff.buffers")
local log_view = require("hgdiff.views.log")
local files_view = require("hgdiff.views.files")
local diff_view = require("hgdiff.views.diff")
local message_view = require("hgdiff.views.message")
local config = require("hgdiff.config")

local M = {}

M.setup = config.setup

local session = nil
local augroup = vim.api.nvim_create_augroup("hgdiff_session", { clear = true })

local function is_open()
    return session ~= nil and vim.api.nvim_tabpage_is_valid(session.tab)
end

-- Tab moves focus to the next pane: files -> commits -> diff -> message -> files.
local function cycle_focus(current_win)
    local order = { session.wins.files, session.wins.log, session.wins.diff, session.wins.message }
    for i, win in ipairs(order) do
        if win == current_win then
            vim.api.nvim_set_current_win(order[i % #order + 1])
            return
        end
    end
end

local function map_common_keys(buf)
    vim.keymap.set("n", "q", M.close, { buffer = buf, desc = "Close hgdiff" })
    vim.keymap.set("n", "<Tab>", function()
        cycle_focus(vim.api.nvim_get_current_win())
    end, { buffer = buf, desc = "Next hgdiff pane" })
end

local actions = {}

function actions.select_source(source)
    session.source = source.rev and { rev = source.rev } or {}
    files_view.render(session)
    diff_view.render(session)
    message_view.render(session)
end

function actions.select_file(path)
    diff_view.render(session, path)
end

local function map_pane_keys()
    vim.keymap.set("n", "<CR>", function()
        log_view.select(session)
    end, { buffer = session.bufs.log, desc = "hgdiff: select commit" })

    vim.keymap.set("n", "<CR>", function()
        files_view.select(session)
    end, { buffer = session.bufs.files, desc = "hgdiff: show file diff / fold directory" })

    vim.keymap.set("n", "u", function()
        session.show_untracked = not session.show_untracked
        files_view.render(session)
    end, { buffer = session.bufs.files, desc = "hgdiff: toggle untracked files" })
end

local function create_session(root)
    local bufs = {
        log = buffers.scratch("hgdiff-log"),
        files = buffers.scratch("hgdiff-files"),
        diff = buffers.scratch("hgdiff-diff"),
        message = buffers.scratch("hgdiff-message"),
    }
    local wins = layout.create(bufs)

    session = {
        root = root,
        tab = wins.tab,
        wins = wins,
        bufs = bufs,
        source = {},
        show_untracked = false,
        log_rows = {},
        log_colors = require("hgdiff.colors").new_state(),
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

    -- The tab can be closed in ways other than q (:tabclose, :q on the last window, ...),
    -- and the global options hgdiff changed must be restored whichever way it happens.
    vim.api.nvim_create_autocmd("TabClosed", {
        group = augroup,
        callback = function()
            if session and not vim.api.nvim_tabpage_is_valid(session.tab) then
                M.close()
            end
        end,
    })
end

-- Repository of the current file, or of the working directory when the file is not in one.
local function find_root()
    local name = vim.api.nvim_buf_get_name(0)
    if name ~= "" then
        local root = hg.root(vim.fs.dirname(name))
        if root then
            return root
        end
    end
    return hg.root(vim.fn.getcwd())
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
        vim.notify("hgdiff: the hg executable was not found in PATH", vim.log.levels.ERROR)
        return
    end

    local root = find_root()
    if not root then
        vim.notify("hgdiff: not inside a Mercurial repository", vim.log.levels.WARN)
        return
    end

    create_session(root)
    log_view.render(session)
    files_view.render(session)
    diff_view.render(session)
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

-- Opens hgdiff, or closes it when already inside its tab.
function M.toggle()
    if is_open() and vim.api.nvim_get_current_tabpage() == session.tab then
        M.close()
    else
        M.open()
    end
end

return M
