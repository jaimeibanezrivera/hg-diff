-- What the diff area shows besides a diff, and how file contents are read: the messages for
-- clean, binary, huge and unreadable files, accents and line endings, and the diff colours.
local t = require("harness")
local hg = require("hg-diff.hg")
local ui = require("ui")
local fixtures = require("fixtures")

local describe, it, eq, truthy = t.describe, t.it, t.eq, t.truthy
local pane, lines, title, wait_for = ui.pane, ui.lines, ui.title, ui.wait_for

if not hg.is_available() then
    io.stderr:write("skipping diff_contents_spec: hg is not installed\n")
    return
end

describe("messages instead of a diff", function()
    it("says there are no changes in a clean working copy", function()
        local repo = fixtures.empty_repo()
        repo.write("a.txt", "one\n")
        repo.commit("first")
        ui.with_session(repo.root, function()
            wait_for(ui.message("No changes"))
            eq({ "No changes" }, lines("diff"))
            eq(false, vim.wo[pane("diff")].diff)
        end)
        repo.cleanup()
    end)

    it("says when a file is too large to show", function()
        local repo = fixtures.empty_repo()
        repo.write("a.txt", "one\n")
        repo.commit("first")
        repo.write("big.txt", string.rep("0123456789\n", 250000)) -- 2.75 MB
        repo.hg("add", "big.txt")
        ui.with_session(repo.root, function()
            wait_for(ui.message("File too large to show: big.txt"))
            eq({ "File too large to show: big.txt" }, lines("diff"))
        end)
        repo.cleanup()
    end)

    it("says when a file cannot be read, for example because it was deleted since", function()
        local repo = fixtures.empty_repo()
        repo.write("a.txt", "one\n")
        repo.commit("first")
        repo.write("a.txt", "one\ntwo\n")
        ui.with_session(repo.root, function()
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
        local repo = fixtures.empty_repo()
        repo.write("naïve café.txt", "héllo\n")
        repo.commit("first")
        repo.write("naïve café.txt", "héllo wörld\r\n")
        ui.with_session(repo.root, function()
            wait_for(ui.showing("naïve café.txt"))
            eq({ "héllo" }, lines("diff_old"))
            eq({ "héllo wörld" }, lines("diff"))
        end)
        repo.cleanup()
    end)

    it("starts on a change at the very first line, even when more changes follow", function()
        local repo = fixtures.empty_repo()
        repo.write(
            "a.txt",
            "one\ntwo\nthree\nfour\nfive\nsix\nseven\neight\nnine\nten\neleven\ntwelve\n"
        )
        repo.commit("first")
        repo.write(
            "a.txt",
            "ONE\ntwo\nthree\nfour\nfive\nsix\nseven\neight\nnine\nten\neleven\nTWELVE\n"
        )
        ui.with_session(repo.root, function()
            wait_for(ui.showing("a.txt"))
            eq(1, vim.api.nvim_win_get_cursor((pane("diff")))[1])
        end)
        repo.cleanup()
    end)

    it("compares an empty new file with nothing", function()
        local repo = fixtures.empty_repo()
        repo.write("a.txt", "one\n")
        repo.commit("first")
        repo.write("empty.txt", "")
        repo.hg("add", "empty.txt")
        ui.with_session(repo.root, function()
            wait_for(ui.showing("empty.txt"))
            eq("Before · (none)", title("diff_old"))
            eq({ "" }, lines("diff"))
            eq(true, vim.wo[pane("diff")].diff)
        end)
        repo.cleanup()
    end)
end)

describe("diff colours read the right way round", function()
    it("maps the colours per side, and mutes the filler", function()
        local repo = fixtures.empty_repo()
        repo.write("a.txt", "keep\nremoved line\nkeep too\n")
        repo.commit("first")
        repo.write("a.txt", "keep\nkeep too\nadded line\n")
        ui.with_session(repo.root, function()
            wait_for(ui.showing("a.txt"))
            local old, new = pane("diff_old"), pane("diff")
            truthy(
                vim.wo[old].winhighlight:find("DiffAdd:HgDiffDiffOnlyBefore", 1, true),
                vim.wo[old].winhighlight
            )
            truthy(vim.wo[old].winhighlight:find("DiffDelete:HgDiffDiffFiller", 1, true))
            eq("DiffDelete:HgDiffDiffFiller", vim.wo[new].winhighlight)
            eq("DiffDelete", vim.api.nvim_get_hl(0, { name = "HgDiffDiffOnlyBefore" }).link)
            eq("NonText", vim.api.nvim_get_hl(0, { name = "HgDiffDiffFiller" }).link)
            truthy(vim.wo[old].fillchars:find("diff:╱", 1, true), vim.wo[old].fillchars)
        end)
        repo.cleanup()
    end)

    it("restores the windows' own colours when the diff is replaced by a message", function()
        local repo = fixtures.empty_repo()
        repo.write("a.txt", "one\n")
        repo.commit("first")
        ui.with_session(repo.root, function()
            -- A clean working copy has no diff, only a message.
            wait_for(ui.message("No changes"))
            eq("", vim.wo[pane("diff_old")].winhighlight)
            eq("", vim.wo[pane("diff")].winhighlight)
        end)
        repo.cleanup()
    end)
end)
