-- More scenarios for the side-by-side diff: choosing commits, quick successive choices, refresh,
-- closing, and the messages shown instead of a diff.
local t = require("harness")
local hg = require("hgdiff.hg")
local ui = require("ui")

local describe, it, eq, truthy = t.describe, t.it, t.eq, t.truthy
local pane, lines, title, wait_for = ui.pane, ui.lines, ui.title, ui.wait_for

if not hg.is_available() then
    io.stderr:write("skipping split_diff_more_spec: hg is not installed\n")
    return
end

local script = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h") .. "/scripts/make-test-repo.sh"

-- A throwaway repository: write files, commit, and run hg in it.
local function new_repo()
    local base = vim.fn.tempname()
    local root = base .. "/repo"
    vim.fn.mkdir(root, "p")
    local repo = { root = root }

    function repo.hg(...)
        local result = vim.system({ "hg", ... }, { cwd = root, env = { HGPLAIN = "1", HGRCPATH = "" }, text = true }):wait()
        assert(result.code == 0, "hg " .. table.concat({ ... }, " ") .. " failed: " .. (result.stderr or ""))
    end

    function repo.write(path, text)
        vim.fn.mkdir(vim.fs.dirname(root .. "/" .. path), "p")
        local handle = assert(io.open(root .. "/" .. path, "wb"))
        handle:write(text)
        handle:close()
    end

    function repo.commit(message)
        repo.hg("commit", "-A", "-m", message, "-u", "Test <test@example.com>", "-d", "2024-01-01 12:00 +0000")
    end

    function repo.cleanup()
        vim.fn.delete(base, "rf")
    end

    repo.hg("init")
    return repo
end

local tabs_before = #vim.api.nvim_list_tabpages()
local laststatus_before = vim.o.laststatus

-- Opens hgdiff in the repository, runs fn, and always closes it again.
local function with_session(root, fn)
    ui.open(root)
    local ok, err = pcall(function()
        -- Both lists must be loaded before a test presses Enter in them.
        wait_for(function()
            local _, log_buf = pane("log")
            local _, files_buf = pane("files")
            return log_buf ~= nil
                and vim.api.nvim_buf_line_count(log_buf) > 1
                and vim.api.nvim_buf_get_lines(files_buf, 0, 1, false)[1] ~= "Loading..."
        end)
        fn()
    end)
    ui.close()
    vim.cmd("cd /")
    if not ok then
        error(err, 0)
    end
end

local function before_title_is(text)
    return function()
        local win = pane("diff")
        return win ~= nil and vim.wo[win].diff and title("diff_old") == text
    end
end

local base_repo = vim.fn.tempname() .. "/repo"
assert(vim.system({ "bash", script, base_repo }, { text = true }):wait().code == 0, "make-test-repo.sh failed")

describe("choosing a commit", function()
    it("opens the first file of the commit and goes back to the working copy", function()
        with_session(base_repo, function()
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
        with_session(base_repo, function()
            ui.select_commit("0")
            wait_for(ui.showing("docs/index.md"))
            eq("Before · (none)", title("diff_old"))
            eq({ "guide" }, lines("diff"))
        end)
    end)

    it("takes the old side of a renamed file from where it came from", function()
        with_session(base_repo, function()
            ui.select_commit("2")
            wait_for(before_title_is("Before · docs/index.md"))
            eq("After · docs/guide/index.md", title("diff"))
            eq({ "guide" }, lines("diff_old"))
            eq({ "guide" }, lines("diff"))
        end)
    end)

    it("opens a merge commit against its first parent", function()
        with_session(base_repo, function()
            ui.select_commit("5")
            wait_for(function()
                local win = pane("diff")
                return win ~= nil and vim.wo[win].diff and title("diff"):find("After · ", 1, true) ~= nil
                    and title("diff") ~= "After · (none)"
            end)
            truthy(vim.wo[pane("diff_old")].diff)
        end)
    end)
end)

describe("quick successive choices", function()
    it("ends up showing the last file chosen, not an earlier one that answered late", function()
        with_session(base_repo, function()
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
        local repo = new_repo()
        repo.write("a.txt", "one\n")
        repo.commit("first")
        repo.write("a.txt", "one\ntwo\n")
        with_session(repo.root, function()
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
    it("does not reset the diff you are looking at, for example when untracked files are toggled", function()
        local repo = new_repo()
        local original = {}
        for i = 1, 30 do
            original[i] = "line " .. i
        end
        repo.write("a.txt", table.concat(original, "\n") .. "\n")
        repo.commit("first")
        original[28] = "changed 28"
        repo.write("a.txt", table.concat(original, "\n") .. "\n")
        with_session(repo.root, function()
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
    end)
end)

describe("panes", function()
    it("Tab visits files, commits, before, after and message, then starts over", function()
        with_session(base_repo, function()
            vim.api.nvim_set_current_win((pane("files")))
            local visited = {}
            for _ = 1, 5 do
                ui.press("<Tab>")
                table.insert(visited, vim.b.hgdiff_pane)
            end
            eq({ "log", "diff_old", "diff", "message", "files" }, visited)
        end)
    end)

    it("closing one window closes all of hgdiff and restores what it changed", function()
        ui.open(base_repo)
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
        local ok, err = pcall(require("hgdiff").open)
        vim.notify = notify
        truthy(ok, tostring(err))
        eq(tabs_before, #vim.api.nvim_list_tabpages(), "no tab was opened")
        truthy(notified and notified:find("no longer exists", 1, true), tostring(notified))
        vim.cmd("cd /")
    end)

    it("refuses politely in a terminal that is too small, and changes nothing", function()
        vim.cmd("cd " .. vim.fn.fnameescape(base_repo))
        vim.o.columns, vim.o.lines = 12, 6
        local notified
        local notify = vim.notify
        vim.notify = function(message)
            notified = message
        end
        local ok, err = pcall(require("hgdiff").open)
        vim.notify = notify
        truthy(ok, tostring(err))
        eq(tabs_before, #vim.api.nvim_list_tabpages(), "no tab was opened")
        eq(laststatus_before, vim.o.laststatus)
        truthy(notified and notified:find("too small", 1, true), tostring(notified))
        vim.o.columns, vim.o.lines = 160, 45
        vim.cmd("cd /")
    end)
end)

describe("messages instead of a diff", function()
    it("says there are no changes in a clean working copy", function()
        local repo = new_repo()
        repo.write("a.txt", "one\n")
        repo.commit("first")
        with_session(repo.root, function()
            wait_for(ui.message("No changes"))
            eq({ "No changes" }, lines("diff"))
            eq(false, vim.wo[pane("diff")].diff)
        end)
        repo.cleanup()
    end)

    it("says when a file is too large to show", function()
        local repo = new_repo()
        repo.write("a.txt", "one\n")
        repo.commit("first")
        repo.write("big.txt", string.rep("0123456789\n", 250000)) -- 2.75 MB
        repo.hg("add", "big.txt")
        with_session(repo.root, function()
            wait_for(ui.message("File too large to show: big.txt"))
            eq({ "File too large to show: big.txt" }, lines("diff"))
        end)
        repo.cleanup()
    end)

    it("says when a file cannot be read, for example because it was deleted since", function()
        local repo = new_repo()
        repo.write("a.txt", "one\n")
        repo.commit("first")
        repo.write("a.txt", "one\ntwo\n")
        with_session(repo.root, function()
            wait_for(ui.showing("a.txt"))
            vim.fn.delete(repo.root .. "/a.txt")
            ui.select_file("a.txt")
            wait_for(function()
                return (lines("diff")[1] or ""):find("Could not read a.txt", 1, true) ~= nil
            end)
            truthy(lines("diff")[1]:find("Could not read a.txt", 1, true))
            eq(false, vim.wo[pane("diff")].diff)
        end)
        repo.cleanup()
    end)
end)

describe("file contents", function()
    it("keeps accents and spaces in names, and ignores Windows line endings", function()
        local repo = new_repo()
        repo.write("naïve café.txt", "héllo\n")
        repo.commit("first")
        repo.write("naïve café.txt", "héllo wörld\r\n")
        with_session(repo.root, function()
            wait_for(ui.showing("naïve café.txt"))
            eq({ "héllo" }, lines("diff_old"))
            eq({ "héllo wörld" }, lines("diff"))
        end)
        repo.cleanup()
    end)

    it("starts on a change at the very first line, even when more changes follow", function()
        local repo = new_repo()
        repo.write("a.txt", "one\ntwo\nthree\nfour\nfive\nsix\nseven\neight\nnine\nten\neleven\ntwelve\n")
        repo.commit("first")
        repo.write("a.txt", "ONE\ntwo\nthree\nfour\nfive\nsix\nseven\neight\nnine\nten\neleven\nTWELVE\n")
        with_session(repo.root, function()
            wait_for(ui.showing("a.txt"))
            eq(1, vim.api.nvim_win_get_cursor((pane("diff")))[1])
        end)
        repo.cleanup()
    end)

    it("compares an empty new file with nothing", function()
        local repo = new_repo()
        repo.write("a.txt", "one\n")
        repo.commit("first")
        repo.write("empty.txt", "")
        repo.hg("add", "empty.txt")
        with_session(repo.root, function()
            wait_for(ui.showing("empty.txt"))
            eq("Before · (none)", title("diff_old"))
            eq({ "" }, lines("diff"))
            eq(true, vim.wo[pane("diff")].diff)
        end)
        repo.cleanup()
    end)
end)

vim.fn.delete(vim.fs.dirname(base_repo), "rf")

describe("diff colours read the right way round", function()
    it("maps the colours per side, and mutes the filler", function()
        local repo = new_repo()
        repo.write("a.txt", "keep\nremoved line\nkeep too\n")
        repo.commit("first")
        repo.write("a.txt", "keep\nkeep too\nadded line\n")
        with_session(repo.root, function()
            wait_for(ui.showing("a.txt"))
            local old, new = pane("diff_old"), pane("diff")
            truthy(vim.wo[old].winhighlight:find("DiffAdd:HgdiffDiffOnlyBefore", 1, true), vim.wo[old].winhighlight)
            truthy(vim.wo[old].winhighlight:find("DiffDelete:HgdiffDiffFiller", 1, true))
            eq("DiffDelete:HgdiffDiffFiller", vim.wo[new].winhighlight)
            eq("DiffDelete", vim.api.nvim_get_hl(0, { name = "HgdiffDiffOnlyBefore" }).link)
            eq("NonText", vim.api.nvim_get_hl(0, { name = "HgdiffDiffFiller" }).link)
            truthy(vim.wo[old].fillchars:find("diff:╱", 1, true), vim.wo[old].fillchars)
        end)
        repo.cleanup()
    end)

    it("restores the windows' own colours when the diff is replaced by a message", function()
        local repo = new_repo()
        repo.write("a.txt", "one\n")
        repo.commit("first")
        with_session(repo.root, function()
            -- A clean working copy has no diff, only a message.
            wait_for(ui.message("No changes"))
            eq("", vim.wo[pane("diff_old")].winhighlight)
            eq("", vim.wo[pane("diff")].winhighlight)
        end)
        repo.cleanup()
    end)
end)
