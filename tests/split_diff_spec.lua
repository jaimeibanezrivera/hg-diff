-- Integration test of the side-by-side diff: opens the real layout on a real repository and
-- looks at the windows and buffers.
local t = require("harness")
local hg = require("hgdiff.hg")

local describe, it, eq, truthy = t.describe, t.it, t.eq, t.truthy

if not hg.is_available() then
    io.stderr:write("skipping split_diff_spec: hg is not installed\n")
    return
end

local script = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h") .. "/scripts/make-test-repo.sh"
local base = vim.fn.tempname()
local root = base .. "/repo"
assert(vim.system({ "bash", script, root }, { text = true }):wait().code == 0, "make-test-repo.sh failed")

-- More working copy changes: a binary file and a rename with an edit.
local function hg_run(...)
    assert(vim.system({ "hg", ... }, { cwd = root, env = { HGPLAIN = "1" } }):wait().code == 0)
end
local binary = assert(io.open(root .. "/blob.bin", "wb"))
binary:write("\0\1\2\3binary\0")
binary:close()
hg_run("add", "blob.bin")
hg_run("mv", "src/lib/util.py", "src/lib/helpers.py")
local helpers = assert(io.open(root .. "/src/lib/helpers.py", "a"))
helpers:write("def helper(): pass\n")
helpers:close()

local ui = require("ui")
local pane, lines, title, wait_for, showing, select_file = ui.pane, ui.lines, ui.title, ui.wait_for, ui.showing, ui.select_file

local tabs_before = #vim.api.nvim_list_tabpages()
local laststatus_before = vim.o.laststatus

ui.open(root)
wait_for(function()
    local win = pane("diff")
    return win ~= nil and vim.wo[win].diff
end)

describe("side-by-side layout", function()
    it("has the old and new version next to each other, with the message below", function()
        local old, new = pane("diff_old"), pane("diff")
        local message = pane("message")
        local old_pos, new_pos = vim.api.nvim_win_get_position(old), vim.api.nvim_win_get_position(new)
        eq(old_pos[1], new_pos[1], "same row")
        truthy(old_pos[2] < new_pos[2], "old is left of new")
        truthy(vim.api.nvim_win_get_position(message)[1] > new_pos[1], "message below the diff")
        truthy(math.abs(vim.api.nvim_win_get_width(old) - vim.api.nvim_win_get_width(new)) <= 1, "equal widths")
    end)

    it("shows the first changed file as soon as the list is loaded", function()
        -- The tree lists directories first, so the first file is the removed docs/guide/index.md.
        eq("Before · docs/guide/index.md", title("diff_old"))
        eq("After · (none)", title("diff"))
        eq({ "guide" }, lines("diff_old"))
        eq({ "" }, lines("diff"), "an empty buffer reads as one empty line")
    end)
end)

describe("side-by-side diff of a modified file", function()
    select_file("main.lua")
    wait_for(showing("src/main.lua"))

    it("puts the committed version on the left and the working copy on the right", function()
        eq({ "print('main')", "print('more')" }, lines("diff_old"))
        eq({ "print('main')", "print('more')", "print('changed')" }, lines("diff"))
    end)

    it("turns on Neovim's diff mode in both windows", function()
        eq(true, vim.wo[pane("diff_old")].diff)
        eq(true, vim.wo[pane("diff")].diff)
    end)

    it("marks the added line with the diff colours", function()
        local win = pane("diff")
        vim.api.nvim_win_call(win, function()
            eq("DiffAdd", vim.fn.synIDattr(vim.fn.diff_hlID(3, 1), "name"))
            eq(0, vim.fn.diff_hlID(1, 1))
        end)
    end)

    it("highlights the code with treesitter on both sides", function()
        local _, old_buf = pane("diff_old")
        local _, new_buf = pane("diff")
        truthy(vim.treesitter.highlighter.active[old_buf] ~= nil, "old side")
        truthy(vim.treesitter.highlighter.active[new_buf] ~= nil, "new side")
    end)

    it("starts on the first change", function()
        eq(3, vim.api.nvim_win_get_cursor((pane("diff")))[1])
    end)
end)

describe("side-by-side diff of a renamed file", function()
    select_file("helpers.py")
    wait_for(showing("src/lib/helpers.py"))

    it("takes the old side from the file it was renamed from", function()
        eq("Before · src/lib/util.py", title("diff_old"))
        eq("After · src/lib/helpers.py", title("diff"))
        eq({ "def util(): return 1" }, lines("diff_old"))
        eq({ "def util(): return 1", "def helper(): pass" }, lines("diff"))
    end)
end)

describe("highlighting", function()
    it("falls back to regex syntax when there is no treesitter parser for the language", function()
        -- Whether a parser is installed depends on the machine, so make the lookup fail.
        local start = vim.treesitter.start
        vim.treesitter.start = function()
            error("no parser for this language")
        end
        select_file("helpers.py") -- shows it again, now without treesitter
        wait_for(function()
            local _, buf = pane("diff")
            return vim.bo[buf].syntax == "python"
        end)
        vim.treesitter.start = start

        local _, new_buf = pane("diff")
        local _, old_buf = pane("diff_old")
        eq("python", vim.bo[new_buf].syntax)
        eq("python", vim.bo[old_buf].syntax)
        eq(nil, vim.treesitter.highlighter.active[new_buf])
    end)
end)

describe("files that cannot be shown side by side", function()
    it("says so for a binary file and turns diff mode off", function()
        select_file("blob.bin")
        wait_for(function()
            return lines("diff")[1] == "Binary file: blob.bin"
        end)
        eq({ "Binary file: blob.bin" }, lines("diff"))
        eq(false, vim.wo[pane("diff")].diff)
    end)

    it("goes back to the side-by-side view for the next ordinary file", function()
        select_file("main.lua")
        wait_for(showing("src/main.lua"))
        eq(true, vim.wo[pane("diff")].diff)
        eq({ "print('main')", "print('more')", "print('changed')" }, lines("diff"))
    end)
end)

describe("closing", function()
    it("closes the tab and restores the settings it changed", function()
        ui.close()
        eq(tabs_before, #vim.api.nvim_list_tabpages())
        eq(laststatus_before, vim.o.laststatus)
    end)
end)

vim.cmd("cd /")
vim.fn.delete(base, "rf")
