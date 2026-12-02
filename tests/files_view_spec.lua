local t = require("harness")
local config = require("hg-diff.config")
local files_view = require("hg-diff.views.files")

local describe, it, eq, truthy = t.describe, t.it, t.eq, t.truthy

local function file(status, path)
    return { status = status, path = path }
end

-- The groups marked on one row, in order, e.g. { "HgDiffStatusAdded" }.
local function groups_on(marks, row)
    local out = {}
    for _, mark in ipairs(marks) do
        if mark[1] == row then
            table.insert(out, mark[4])
        end
    end
    return out
end

local function has_mark(marks, row, from, to, group)
    for _, m in ipairs(marks) do
        if m[1] == row and m[2] == from and (to == nil or m[3] == to) and m[4] == group then
            return true
        end
    end
    return false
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

    it("gives each file row its status and, for a rename, where it came from", function()
        local _, rows = files_view.build(
            { { status = "A", path = "new.lua", from = "old.lua" } },
            {}
        )
        eq({ [1] = { file = "new.lua", status = "A", from = "old.lua" } }, rows)
    end)

    it("says what Enter does on each line", function()
        local _, rows = files_view.build(files, {})
        eq({
            [1] = { dir = "src" },
            [2] = { dir = "src/lib" },
            [3] = { file = "src/lib/added.lua", status = "A" },
            [4] = { file = "src/main.lua", status = "M" },
        }, rows)
    end)

    it("colours the status letter by status", function()
        local _, _, marks = files_view.build(files, {})
        eq(
            { 3, 0, 1, "HgDiffStatusAdded" },
            vim.tbl_filter(function(m)
                return m[1] == 3
            end, marks)[1]
        )
        eq("HgDiffStatusModified", groups_on(marks, 4)[1])
    end)

    it("colours directories", function()
        local _, _, marks = files_view.build(files, {})
        eq({ "HgDiffDirectory", "HgDiffDirectory" }, groups_on(marks, 1))
    end)

    it("dims the name of an untracked file as well as its status", function()
        local _, _, marks = files_view.build({ file("?", "notes.txt") }, {})
        eq({ "HgDiffStatusUntracked", "HgDiffStatusUntracked" }, groups_on(marks, 1))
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
        truthy(
            vim.tbl_contains(groups_on(marks, 1), "HgDiffFileIcon"),
            "the icon should be coloured"
        )
        config.setup({ icons = false })
    end)

    it("uses a folder glyph that shows whether the directory is open", function()
        config.setup({ icons = true })
        local open = files_view.build({ file("M", "a/b.lua"), file("M", "a/c.lua") }, {})
        local folded = files_view.build(
            { file("M", "a/b.lua"), file("M", "a/c.lua") },
            { a = true }
        )
        eq("  " .. vim.fn.nr2char(0xf07c) .. " a/", open[1])
        eq("  " .. vim.fn.nr2char(0xf07b) .. " a/", folded[1])
        config.setup({ icons = false })
    end)
end)

describe("files pane line counts", function()
    config.setup({ icons = false })

    local files = { file("M", "src/main.lua"), file("A", "src/lib/added.lua") }
    local stats = {
        ["src/main.lua"] = { added = 3, removed = 1 },
        ["src/lib/added.lua"] = { added = 10, removed = 0 },
    }
    local width = 30

    local function dw(text)
        return vim.fn.strdisplaywidth(text)
    end

    it("shows each file's counts at the right edge", function()
        local lines = files_view.build(files, {}, stats, width)
        truthy(vim.endswith(lines[4], "+3 -1"), lines[4])
        truthy(vim.startswith(lines[4], "M   main.lua"), lines[4])
        eq(width, dw(lines[4]))
        truthy(vim.endswith(lines[3], "+10"), lines[3])
        eq(width, dw(lines[3]))
    end)

    it("shows the totals of everything under a directory", function()
        local lines = files_view.build(files, {}, stats, width)
        truthy(vim.endswith(lines[1], "+13 -1"), "src: " .. lines[1])
        truthy(vim.endswith(lines[2], "+10"), "src/lib: " .. lines[2])
    end)

    it("still shows the totals on a folded directory", function()
        local lines = files_view.build(files, { src = true }, stats, width)
        eq(1, #lines)
        truthy(vim.endswith(lines[1], "+13 -1"), lines[1])
    end)

    it("shows only the side that has lines", function()
        local lines = files_view.build(
            { file("R", "gone.txt") },
            {},
            { ["gone.txt"] = { added = 0, removed = 2 } },
            width
        )
        truthy(vim.endswith(lines[1], "-2") and not lines[1]:find("+", 1, true), lines[1])
    end)

    it("shows nothing for a file with no changed lines, such as a pure rename", function()
        local lines = files_view.build(
            { file("A", "x.txt") },
            {},
            { ["x.txt"] = { added = 0, removed = 0 } },
            width
        )
        eq({ "A x.txt" }, lines)
    end)

    it("says 'bin' for binary files and leaves them out of the totals", function()
        local binary = { file("A", "img/logo.png"), file("M", "img/a.txt") }
        local lines = files_view.build(binary, {}, {
            ["img/logo.png"] = { binary = true },
            ["img/a.txt"] = { added = 2, removed = 0 },
        }, width)
        -- Sorted by name: the directory, then a.txt, then logo.png.
        truthy(vim.endswith(lines[1], "+2"), "directory total: " .. lines[1])
        truthy(vim.endswith(lines[2], "+2"), "a.txt: " .. lines[2])
        truthy(vim.endswith(lines[3], "bin"), "logo.png: " .. lines[3])
    end)

    it("shows nothing for files without counts, such as untracked and missing ones", function()
        local lines = files_view.build(
            { file("?", "notes.txt"), file("!", "Makefile") },
            {},
            {},
            width
        )
        eq({ "! Makefile", "? notes.txt" }, lines)
    end)

    it("looks the same as before when there are no counts yet or no width", function()
        local plain = files_view.build(files, {})
        eq(plain, (files_view.build(files, {}, nil, width)))
        eq(plain, (files_view.build(files, {}, stats, nil)))
    end)

    it("colours the numbers", function()
        local lines, _, marks = files_view.build(files, {}, stats, width)
        local len = #lines[4]
        truthy(has_mark(marks, 4, len - 5, len - 3, "HgDiffDiffAdded"), "added")
        truthy(has_mark(marks, 4, len - 2, len, "HgDiffDiffRemoved"), "removed")
    end)

    it("colours 'bin' as a note, not as an addition", function()
        local lines, _, marks = files_view.build(
            { file("A", "logo.png") },
            {},
            { ["logo.png"] = { binary = true } },
            width
        )
        truthy(has_mark(marks, 1, #lines[1] - 3, #lines[1], "HgDiffDiffBinary"))
    end)

    it("cuts a long file name short so the numbers always fit", function()
        local name = "a_very_long_file_name_indeed.lua"
        local lines = files_view.build(
            { file("M", name) },
            {},
            { [name] = { added = 5, removed = 0 } },
            24
        )
        eq(24, dw(lines[1]))
        truthy(vim.endswith(lines[1], "+5"), lines[1])
        truthy(lines[1]:find("…", 1, true), "expected an ellipsis: " .. lines[1])
    end)

    it("keeps the colour of a cut directory name inside the part that is left", function()
        -- Directory names are coloured (file names are not), so this shows whether the colour
        -- is cut along with the name instead of spilling over the gap and the numbers.
        local path = "a_very_long_directory_name_here/x.lua"
        local lines, _, marks = files_view.build(
            { file("M", path) },
            {},
            { [path] = { added = 5, removed = 0 } },
            24
        )
        eq(24, dw(lines[1]))
        truthy(vim.endswith(lines[1], "+5"), lines[1])
        local cut = lines[1]:find("…", 1, true) + #"…" - 1
        local coloured_name = false
        for _, m in ipairs(marks) do
            if m[1] == 1 and m[4] == "HgDiffDirectory" then
                coloured_name = true
                truthy(m[3] <= cut, "directory colour runs past the cut: " .. vim.inspect(m))
            end
        end
        truthy(coloured_name, "the directory name should be coloured")
    end)

    it("keeps every range inside its line", function()
        local lines, _, marks = files_view.build(files, {}, stats, width)
        for _, m in ipairs(marks) do
            truthy(m[2] < m[3] and m[3] <= #lines[m[1]], "range out of bounds: " .. vim.inspect(m))
        end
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
        eq(
            "Commit 577 (3)",
            files_view.title(
                { rev = "577" },
                false,
                { file("A", "a"), file("A", "b"), file("M", "c") }
            )
        )
    end)
end)
