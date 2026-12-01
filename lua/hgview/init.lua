-- Entry point. Owns the session state and wires the panes together.
local hg = require("hgview.hg")
local layout = require("hgview.layout")
local buffers = require("hgview.buffers")
local log_view = require("hgview.views.log")
local files_view = require("hgview.views.files")
local diff_view = require("hgview.views.diff")

local M = {}

local config = {
    log_limit = 50,
}

local session = nil

function M.setup(opts)
    config = vim.tbl_extend("force", config, opts or {})
end

local function is_open()
    return session ~= nil and vim.api.nvim_tabpage_is_valid(session.tab)
end

-- Moves focus to the next pane in files -> log -> diff order.
local function cycle_focus(current_win)
    local order = { session.wins.files, session.wins.log, session.wins.diff }
    for i, win in ipairs(order) do
        if win == current_win then
            vim.api.nvim_set_current_win(order[i % #order + 1])
            return
        end
    end
end

local function map_common_keys(buf)
    vim.keymap.set("n", "q", M.close, { buffer = buf, desc = "Close hgview" })
    vim.keymap.set("n", "<Tab>", function()
        cycle_focus(vim.api.nvim_get_current_win())
    end, { buffer = buf, desc = "Next hgview pane" })
end

local actions = {}

function actions.select_source(source)
    session.source = source.rev and { rev = source.rev } or {}
    files_view.render(session)
    diff_view.render(session)
end

function actions.select_file(path)
    diff_view.render(session, path)
end

local function create_session(root)
    local wins = layout.create()

    session = {
        root = root,
        tab = wins.tab,
        config = config,
        wins = wins,
        bufs = {
            log = buffers.scratch("hgview-log"),
            files = buffers.scratch("hgview-files"),
            diff = buffers.scratch("diff"),
        },
        source = {},
        show_untracked = false,
        actions = actions,
    }

    vim.api.nvim_win_set_buf(wins.log, session.bufs.log)
    for _, win in pairs(wins) do
        if type(win) == "number" and win ~= wins.tab then
            vim.wo[win].number = false
            vim.wo[win].relativenumber = false
            vim.wo[win].signcolumn = "no"
        end
    end
    vim.wo[wins.log].wrap = false
    vim.api.nvim_win_set_buf(wins.files, session.bufs.files)
    vim.api.nvim_win_set_buf(wins.diff, session.bufs.diff)

    for _, buf in pairs(session.bufs) do
        map_common_keys(buf)
    end

    vim.keymap.set("n", "<CR>", function()
        log_view.select(session)
    end, { buffer = session.bufs.log, desc = "hgview: select commit" })


    vim.keymap.set("n", "<CR>", function()
        files_view.select(session)
    end, { buffer = session.bufs.files, desc = "hgview: select file" })

    vim.keymap.set("n", "u", function()
        session.show_untracked = not session.show_untracked
        files_view.render(session)
    end, { buffer = session.bufs.files, desc = "hgview: toggle untracked files" })
end

function M.open()
    if is_open() then
        vim.api.nvim_set_current_tabpage(session.tab)
        return
    end

    local root = hg.root(vim.fn.getcwd())
    if not root then
        vim.notify("hgview: not inside a Mercurial repository", vim.log.levels.WARN)
        return
    end

    create_session(root)
    log_view.render(session)
    files_view.render(session)
    diff_view.render(session)
    vim.api.nvim_set_current_win(session.wins.files)
end

function M.close()
    if is_open() then
        layout.close(session.tab)
    end
    session = nil
end

-- Opens hgview, or closes it when already inside its tab.
function M.toggle()
    if is_open() and vim.api.nvim_get_current_tabpage() == session.tab then
        M.close()
    else
        M.open()
    end
end

return M
