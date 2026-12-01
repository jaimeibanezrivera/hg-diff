local t = require("harness")
local config = require("hgdiff.config")
local files_view = require("hgdiff.views.files")

local describe, it, eq, truthy = t.describe, t.it, t.eq, t.truthy

local function file(status, path)
    return { status = status, path = path }
end

-- The groups marked on one row, in order, e.g. { "HgdiffStatusAdded" }.
local function groups_on(marks, row)
    local out = {}
    for _, mark in ipairs(marks) do
        if mark[1] == row then
            table.insert(out, mark[4])
        end
    end
    return out
end

describe("files pane lines", function()
    config.setup({ icons = false })

    local files = { file("M", "src/main.lua"), file("A", "src/lib/added.lua") }

    it("draws the tree with a status gutter and fold arrows", function()
        local lines = files_view.build(files, {})
        eq({
            "  ▾ src/",
            "    ▾ lib/",
            "A     added.lua",
            "M   main.lua",
        }, lines)
    end)

    it("says what Enter does on each line", function()
        local _, rows = files_view.build(files, {})
        eq({
            [1] = { dir = "src" },
            [2] = { dir = "src/lib" },
            [3] = { file = "src/lib/added.lua" },
            [4] = { file = "src/main.lua" },
        }, rows)
    end)

    it("colours the status letter by status", function()
        local _, _, marks = files_view.build(files, {})
        eq({ 3, 0, 1, "HgdiffStatusAdded" }, vim.tbl_filter(function(m)
            return m[1] == 3
        end, marks)[1])
        eq("HgdiffStatusModified", groups_on(marks, 4)[1])
    end)

    it("colours directories", function()
        local _, _, marks = files_view.build(files, {})
        eq({ "HgdiffDirectory", "HgdiffDirectory" }, groups_on(marks, 1))
    end)

    it("dims the name of an untracked file as well as its status", function()
        local _, _, marks = files_view.build({ file("?", "notes.txt") }, {})
        eq({ "HgdiffStatusUntracked", "HgdiffStatusUntracked" }, groups_on(marks, 1))
    end)

    it("folds a directory: a right arrow and no children", function()
        local lines, rows = files_view.build(files, { src = true })
        eq({ "  ▸ src/" }, lines)
        eq({ [1] = { dir = "src" } }, rows)
    end)

    it("says so when there is nothing to show", function()
        local lines, rows, marks = files_view.build({}, {})
        eq({ "No changes" }, lines)
        eq({}, rows)
        eq({}, marks)
    end)

    it("keeps every colour range inside its line", function()
        local lines, _, marks = files_view.build(files, {})
        for _, m in ipairs(marks) do
            truthy(m[2] < m[3] and m[3] <= #lines[m[1]], "range out of bounds: " .. vim.inspect(m))
        end
    end)

    it("puts an icon before the name when icons are on", function()
        config.setup({ icons = true })
        local lines, _, marks = files_view.build({ file("M", "a.lua") }, {})
        -- Without an icon plugin (as here) a generic file glyph is used.
        eq("M " .. vim.fn.nr2char(0xf016) .. " a.lua", lines[1])
        truthy(vim.tbl_contains(groups_on(marks, 1), "HgdiffFileIcon"), "the icon should be coloured")
        config.setup({ icons = false })
    end)

    it("uses a folder glyph that shows whether the directory is open", function()
        config.setup({ icons = true })
        local open = files_view.build({ file("M", "a/b.lua"), file("M", "a/c.lua") }, {})
        local folded = files_view.build({ file("M", "a/b.lua"), file("M", "a/c.lua") }, { a = true })
        eq("  " .. vim.fn.nr2char(0xf07c) .. " a/", open[1])
        eq("  " .. vim.fn.nr2char(0xf07b) .. " a/", folded[1])
        config.setup({ icons = false })
    end)
end)

describe("files pane title", function()
    it("counts tracked files, and offers untracked ones in the working copy", function()
        local files = { file("M", "a"), file("A", "b") }
        eq("Working copy (2) · u: show untracked", files_view.title({}, false, files))
    end)

    it("counts untracked files separately once shown", function()
        local files = { file("M", "a"), file("?", "b"), file("?", "c") }
        eq("Working copy (1) · 2 untracked", files_view.title({}, true, files))
    end)

    it("does not mention untracked files when there are none", function()
        eq("Working copy (1)", files_view.title({}, true, { file("M", "a") }))
    end)

    it("names the commit and never mentions untracked files for one", function()
        eq("Commit 577 (3)", files_view.title({ rev = "577" }, false, { file("A", "a"), file("A", "b"), file("M", "c") }))
    end)
end)
