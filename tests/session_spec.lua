-- The hg-diff session as a whole: choosing commits and files, quick successive choices, refresh,
-- cycling and closing the panes, and refusing to open where it cannot. Opens the real layout on
-- the standard test repository (and on small ones built per test).
local t = require("harness")
local hg = require("hg-diff.hg")
local ui = require("ui")
local fixtures = require("fixtures")

local describe, it, eq, truthy = t.describe, t.it, t.eq, t.truthy
local pane, lines, title, wait_for = ui.pane, ui.lines, ui.title, ui.wait_for

if not hg.is_available() then
    io.stderr:write("skipping session_spec: hg is not installed\n")
    return
end

local standard = fixtures.standard_repo()

local tabs_before = #vim.api.nvim_list_tabpages()
local laststatus_before = vim.o.laststatus

local function before_title_is(text)
    return function()
        local win = pane("diff")
        return win ~= nil and vim.wo[win].diff and title("diff_old") == text
    end
end

describe("choosing a commit", function()
    it("opens the first file of the commit and goes back to the working copy", function()
        ui.with_session(standard.root, function()
            ui.select_commit("1")
            wait_for(ui.showing("src/components/ui/button.js"))
            eq("Before · (none)", title("diff_old"))
            eq({ "button" }, lines("diff"))

            ui.select_working_copy()
            wait_for(before_title_is("Before · docs/guide/index.md"))
            eq("After · (none)", title("diff"))
        end)
    end)

    it("shows every file of the root commit as new", function()
        ui.with_session(standard.root, function()
            ui.select_commit("0")
            wait_for(ui.showing("docs/index.md"))
            eq("Before · (none)", title("diff_old"))
            eq({ "guide" }, lines("diff"))
        end)
    end)

    it("takes the old side of a renamed file from where it came from", function()
        ui.with_session(standard.root, function()
            ui.select_commit("2")
            wait_for(before_title_is("Before · docs/index.md"))
            eq("After · docs/guide/index.md", title("diff"))
            eq({ "guide" }, lines("diff_old"))
            eq({ "guide" }, lines("diff"))
        end)
    end)

    it("opens a merge commit against its first parent", function()
        ui.with_session(standard.root, function()
            ui.select_commit("5")
            wait_for(function()
                local win = pane("diff")
                return win ~= nil
                    and vim.wo[win].diff
                    and title("diff"):find("After · ", 1, true) ~= nil
                    and title("diff") ~= "After · (none)"
            end)
            truthy(vim.wo[pane("diff_old")].diff)
        end)
    end)
end)

describe("quick successive choices", function()
    it("ends up showing the last file chosen, not an earlier one that answered late", function()
        ui.with_session(standard.root, function()
            ui.select_file("main.lua")
            ui.select_file("added.lua")
            wait_for(ui.showing("src/lib/added.lua"))
            vim.wait(300)
            eq("After · src/lib/added.lua", title("diff"))
            eq({ "print('added')" }, lines("diff"))
        end)
    end)
end)

describe("refresh", function()
    it("shows changes made on disk after R", function()
        local repo = fixtures.empty_repo()
        repo.write("a.txt", "one\n")
        repo.commit("first")
        repo.write("a.txt", "one\ntwo\n")
        ui.with_session(repo.root, function()
            wait_for(ui.showing("a.txt"))
            eq({ "one", "two" }, lines("diff"))

            repo.write("a.txt", "one\ntwo\nthree\n")
            vim.api.nvim_set_current_win((pane("files")))
            ui.press("R")
            wait_for(function()
                return #lines("diff") == 3
            end)
            eq({ "one", "two", "three" }, lines("diff"))
        end)
        repo.cleanup()
    end)
end)

describe("reloading the file list", function()
    it(
        "does not reset the diff you are looking at, for example when untracked files are toggled",
        function()
            local repo = fixtures.empty_repo()
            local original = {}
            for i = 1, 30 do
                original[i] = "line " .. i
            end
            repo.write("a.txt", table.concat(original, "\n") .. "\n")
            repo.commit("first")
            original[28] = "changed 28"
            repo.write("a.txt", table.concat(original, "\n") .. "\n")
            ui.with_session(repo.root, function()
                wait_for(ui.showing("a.txt"))
                local win = pane("diff")
                -- Showing a file starts on its first change; move away from it.
                vim.api.nvim_win_set_cursor(win, { 5, 0 })

                vim.api.nvim_set_current_win((pane("files")))
                ui.press("u") -- reloads the file list
                vim.wait(600) -- long enough for the reloaded list, and for a re-render if there were one
                eq(5, vim.api.nvim_win_get_cursor(win)[1], "the diff was left alone")
            end)
            repo.cleanup()
        end
    )
end)

describe("panes", function()
    it("Tab visits files, commits, before, after and message, then starts over", function()
        ui.with_session(standard.root, function()
            vim.api.nvim_set_current_win((pane("files")))
            local visited = {}
            for _ = 1, 5 do
                ui.press("<Tab>")
                table.insert(visited, vim.b.hg_diff_pane)
            end
            eq({ "log", "diff_old", "diff", "message", "files" }, visited)
        end)
    end)

    it("closing one window closes all of hg-diff and restores what it changed", function()
        ui.open(standard.root)
        wait_for(function()
            local win = pane("diff")
            return win ~= nil and vim.wo[win].diff
        end)
        vim.api.nvim_win_close((pane("diff")), true)
        wait_for(function()
            return #vim.api.nvim_list_tabpages() == tabs_before
        end)
        eq(tabs_before, #vim.api.nvim_list_tabpages())
        eq(laststatus_before, vim.o.laststatus)
        vim.cmd("cd /")
    end)

    it("says so, instead of raising, when the working directory was deleted", function()
        local gone = vim.fn.tempname()
        vim.fn.mkdir(gone, "p")
        vim.cmd("cd " .. vim.fn.fnameescape(gone))
        vim.cmd("enew")
        vim.fn.delete(gone, "d")
        local notified
        local notify = vim.notify
        vim.notify = function(message)
            notified = message
        end
        local ok, err = pcall(require("hg-diff").open)
        vim.notify = notify
        truthy(ok, tostring(err))
        eq(tabs_before, #vim.api.nvim_list_tabpages(), "no tab was opened")
        truthy(notified and notified:find("no longer exists", 1, true), tostring(notified))
        vim.cmd("cd /")
    end)

    it("refuses politely in a terminal that is too small, and changes nothing", function()
        vim.cmd("cd " .. vim.fn.fnameescape(standard.root))
        vim.o.columns, vim.o.lines = 12, 6
        local notified
        local notify = vim.notify
        vim.notify = function(message)
            notified = message
        end
        local ok, err = pcall(require("hg-diff").open)
        vim.notify = notify
        truthy(ok, tostring(err))
        eq(tabs_before, #vim.api.nvim_list_tabpages(), "no tab was opened")
        eq(laststatus_before, vim.o.laststatus)
        truthy(notified and notified:find("too small", 1, true), tostring(notified))
        vim.o.columns, vim.o.lines = 160, 45
        vim.cmd("cd /")
    end)
end)

standard.cleanup()
