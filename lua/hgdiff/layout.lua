-- Window layout: a new tab with the files and commits panes on the left, and the
-- diff above a short commit-message pane on the right. Plain splits, so Vim's window movement and other plugins work.
-- Each pane shows its title in a winbar; the focused pane's title is highlighted.
local M = {}

local PANES = { "files", "log", "diff", "message" }
local TITLES = { files = "Files", log = "Commits", diff = "Diff", message = "Message" }
local MESSAGE_HEIGHT = 8
local augroup = vim.api.nvim_create_augroup("hgdiff_layout", { clear = true })

local active = nil

local function define_highlights()
    vim.api.nvim_set_hl(0, "HgdiffTitleActive", { link = "Title", default = true })
    vim.api.nvim_set_hl(0, "HgdiffTitleInactive", { link = "Comment", default = true })
end

local function set_titles(focused)
    active.focused = focused
    for _, name in ipairs(PANES) do
        local win = active.wins[name]
        if vim.api.nvim_win_is_valid(win) then
            local group = name == focused and "HgdiffTitleActive" or "HgdiffTitleInactive"
            local text = (active.titles[name] or TITLES[name]):gsub("%%", "%%%%")
            vim.wo[win].winbar = string.format("%%#%s# %s %%*", group, text)
        end
    end
end

-- Replaces a pane's winbar title, e.g. "Commit 577 (3)" for the files pane.
function M.set_title(pane, text)
    if active then
        active.titles[pane] = text
        set_titles(active.focused)
    end
end

-- Creates the tab and the four panes. bufs maps pane name -> buffer.
function M.create(bufs)
    vim.cmd("tabnew")
    local tab = vim.api.nvim_get_current_tabpage()
    local diff = vim.api.nvim_get_current_win()

    -- "leftabove vsplit" makes the new window current; "split" puts files above log.
    vim.cmd("leftabove vsplit")
    local log = vim.api.nvim_get_current_win()
    vim.cmd("split")
    local files = vim.api.nvim_get_current_win()

    -- Split the diff only after the left column exists, so the message pane stays
    -- in the right column instead of spanning the full width.
    vim.api.nvim_set_current_win(diff)
    vim.cmd("belowright split")
    local message = vim.api.nvim_get_current_win()

    local wins = { files = files, log = log, diff = diff, message = message }
    for name, win in pairs(wins) do
        vim.api.nvim_win_set_buf(win, bufs[name])
        vim.wo[win].number = false
        vim.wo[win].relativenumber = false
        vim.wo[win].signcolumn = "no"
        vim.wo[win].wrap = false
    end
    vim.api.nvim_win_set_width(files, math.floor(vim.o.columns * 0.3))
    vim.wo[message].winfixheight = true
    -- Commit messages are prose, so wrap them instead of cutting them off.
    vim.wo[message].wrap = true
    vim.wo[message].linebreak = true

    active = {
        tab = tab,
        wins = wins,
        titles = {},
        saved = { laststatus = vim.o.laststatus, fillchars = vim.o.fillchars },
    }

    -- No statuslines (the winbar titles replace them). Horizontal dividers are
    -- blanked so no bar shows between stacked panes; the vertical divider stays.
    vim.o.laststatus = 0
    vim.o.fillchars = "vert:│,horiz: ,eob: "
    -- Sized after hiding the statusline, which frees a line that would otherwise go here.
    vim.api.nvim_win_set_height(message, MESSAGE_HEIGHT)

    define_highlights()
    set_titles("files")
    vim.api.nvim_set_current_win(files)

    vim.api.nvim_clear_autocmds({ group = augroup })
    vim.api.nvim_create_autocmd("WinEnter", {
        group = augroup,
        callback = function()
            local current = vim.api.nvim_get_current_win()
            for _, name in ipairs(PANES) do
                if wins[name] == current then
                    set_titles(name)
                end
            end
        end,
    })

    return vim.tbl_extend("force", { tab = tab }, wins)
end

function M.close(tab)
    if active then
        vim.o.laststatus = active.saved.laststatus
        vim.o.fillchars = active.saved.fillchars
    end
    active = nil
    vim.api.nvim_clear_autocmds({ group = augroup })
    if vim.api.nvim_tabpage_is_valid(tab) then
        vim.api.nvim_set_current_tabpage(tab)
        vim.cmd("tabclose")
    end
end

return M
