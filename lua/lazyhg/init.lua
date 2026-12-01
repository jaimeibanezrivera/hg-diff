-- Entry point. Owns the session state and wires the panes together.
local hg = require("lazyhg.hg")
local layout = require("lazyhg.layout")
local buffers = require("lazyhg.buffers")
local log_view = require("lazyhg.views.log")
local files_view = require("lazyhg.views.files")
local diff_view = require("lazyhg.views.diff")

local M = {}

local session = nil

local function is_open()
    return session ~= nil and vim.api.nvim_tabpage_is_valid(session.tab)
end

-- Tab moves focus to the next pane: files -> commits -> diff -> files.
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
    vim.keymap.set("n", "q", M.close, { buffer = buf, desc = "Close lazyhg" })
    vim.keymap.set("n", "<Tab>", function()
        cycle_focus(vim.api.nvim_get_current_win())
    end, { buffer = buf, desc = "Next lazyhg pane" })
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

local function map_pane_keys()
    vim.keymap.set("n", "<CR>", function()
        log_view.select(session)
    end, { buffer = session.bufs.log, desc = "lazyhg: select commit" })

    vim.keymap.set("n", "<CR>", function()
        files_view.select(session)
    end, { buffer = session.bufs.files, desc = "lazyhg: select file" })

    vim.keymap.set("n", "u", function()
        session.show_untracked = not session.show_untracked
        files_view.render(session)
    end, { buffer = session.bufs.files, desc = "lazyhg: toggle untracked files" })
end

local function create_session(root)
    local bufs = {
        log = buffers.scratch("lazyhg-log"),
        files = buffers.scratch("lazyhg-files"),
        diff = buffers.scratch("lazyhg-diff"),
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
        file_rows = {},
        actions = actions,
    }

    for _, buf in pairs(bufs) do
        map_common_keys(buf)
    end
    map_pane_keys()
end

function M.open()
    if is_open() then
        vim.api.nvim_set_current_tabpage(session.tab)
        return
    end

    local root = hg.root(vim.fn.getcwd())
    if not root then
        vim.notify("lazyhg: not inside a Mercurial repository", vim.log.levels.WARN)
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

-- Opens lazyhg, or closes it when already inside its tab.
function M.toggle()
    if is_open() and vim.api.nvim_get_current_tabpage() == session.tab then
        M.close()
    else
        M.open()
    end
end

return M
