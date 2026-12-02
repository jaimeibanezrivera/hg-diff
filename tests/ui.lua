-- Helpers for the tests that open the real hg-diff layout: finding panes, reading what they
-- show, pressing keys in them, and waiting for the asynchronous hg answers.
local M = {}

local hg_diff = require("hg-diff")

function M.open(root)
    vim.o.columns, vim.o.lines = 160, 45
    vim.cmd("cd " .. vim.fn.fnameescape(root))
    hg_diff.open()
end

function M.close()
    hg_diff.close()
end

-- The window and buffer of a pane ("files", "log", "diff_old", "diff", "message").
function M.pane(name)
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        local buf = vim.api.nvim_win_get_buf(win)
        if vim.b[buf].hg_diff_pane == name then
            return win, buf
        end
    end
end

function M.lines(name)
    local _, buf = M.pane(name)
    return vim.api.nvim_buf_get_lines(buf, 0, -1, false)
end

-- The pane's title, without the highlight codes and padding.
function M.title(name)
    local win = M.pane(name)
    local text = vim.wo[win].winbar:gsub("%%#%w+#", ""):gsub("%%%*", "")
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

function M.wait_for(condition)
    vim.wait(5000, condition, 20)
    vim.wait(100) -- let the rest of the answer land
end

-- True when the side-by-side view shows this path.
function M.showing(path)
    return function()
        local win = M.pane("diff")
        return win ~= nil and M.title("diff"):find(path, 1, true) ~= nil and vim.wo[win].diff
    end
end

-- True once the diff area shows exactly this message.
function M.message(text)
    return function()
        local win = M.pane("diff")
        return win ~= nil and not vim.wo[win].diff and M.lines("diff")[1] == text
    end
end

-- Opens hg-diff in the repository, waits until the commit and file lists are loaded (a test must
-- not press Enter in them before), runs fn, and always closes hg-diff again.
function M.with_session(root, fn)
    M.open(root)
    local ok, err = pcall(function()
        M.wait_for(function()
            local _, log_buf = M.pane("log")
            local _, files_buf = M.pane("files")
            return log_buf ~= nil
                and vim.api.nvim_buf_line_count(log_buf) > 1
                and vim.api.nvim_buf_get_lines(files_buf, 0, 1, false)[1] ~= "Loading..."
        end)
        fn()
    end)
    M.close()
    vim.cmd("cd /")
    if not ok then
        error(err, 0)
    end
end

function M.press(keys)
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), "x", false)
end

-- Moves to the first line of a pane that contains the text and presses Enter there. The lists
-- fill in asynchronously, so the line is waited for a few seconds.
function M.enter_on(name, text, opts)
    local function find()
        local win, buf = M.pane(name)
        if not win then
            return nil
        end
        for number, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
            if
                line:find(text, 1, not (opts and opts.pattern))
                and not (opts and opts.skip_directories and line:find("/$"))
            then
                return win, number
            end
        end
    end

    vim.wait(3000, function()
        return find() ~= nil
    end, 20)
    local win, number = find()
    if not win then
        error("no line with " .. text .. " in " .. name)
    end
    vim.api.nvim_set_current_win(win)
    vim.api.nvim_win_set_cursor(win, { number, 0 })
    M.press("<CR>")
end

function M.select_file(name)
    M.enter_on("files", name, { skip_directories = true })
end

-- Selects a commit in the log by its revision number ("1", "12", ...).
function M.select_commit(rev)
    M.enter_on("log", "^" .. rev .. "%s", { pattern = true })
end

function M.select_working_copy()
    M.enter_on("log", "Working copy")
end

return M
