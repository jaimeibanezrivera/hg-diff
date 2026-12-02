local t = require("harness")
local hg = require("hg-diff.hg")
local diff_view = require("hg-diff.views.diff")

local describe, it, eq = t.describe, t.it, t.eq

describe("where the two sides of a diff come from", function()
    local sources = diff_view.sources

    it("compares a modified file in a commit with the same file in the first parent", function()
        eq({
            old = { rev = "p1(7)", path = "a.lua" },
            new = { rev = "7", path = "a.lua" },
        }, sources({ file = "a.lua", status = "M" }, { rev = "7" }))
    end)

    it("has no old side for an added file", function()
        eq(
            { old = nil, new = { rev = "7", path = "a.lua" } },
            sources({ file = "a.lua", status = "A" }, { rev = "7" })
        )
    end)

    it("has no new side for a removed file", function()
        eq(
            { old = { rev = "p1(7)", path = "a.lua" }, new = nil },
            sources({ file = "a.lua", status = "R" }, { rev = "7" })
        )
    end)

    it("starts a renamed file from the file it came from", function()
        eq({
            old = { rev = "p1(7)", path = "old name.lua" },
            new = { rev = "7", path = "new name.lua" },
        }, sources(
            { file = "new name.lua", status = "A", from = "old name.lua" },
            { rev = "7" }
        ))
    end)

    it("compares the working copy with its parent, and reads the new side from disk", function()
        eq({
            old = { rev = ".", path = "a.lua" },
            new = { working = true, path = "a.lua" },
        }, sources({ file = "a.lua", status = "M" }, {}))
    end)

    it("shows a file that is missing from disk with an empty new side", function()
        eq(
            { old = { rev = ".", path = "Makefile" }, new = nil },
            sources({ file = "Makefile", status = "!" }, {})
        )
    end)

    it("shows an untracked file as all new", function()
        eq(
            { old = nil, new = { working = true, path = "notes.txt" } },
            sources({ file = "notes.txt", status = "?" }, {})
        )
    end)

    it("handles a rename in the working copy", function()
        eq({
            old = { rev = ".", path = "old.lua" },
            new = { working = true, path = "new.lua" },
        }, sources({ file = "new.lua", status = "A", from = "old.lua" }, {}))
    end)
end)

describe("file content as lines", function()
    local to_lines = diff_view.to_lines

    it("has no lines for an empty file, so diff mode compares against nothing", function()
        eq({}, to_lines(""))
    end)

    it("drops the empty line after the final newline", function()
        eq({ "a", "b" }, to_lines("a\nb\n"))
    end)

    it("keeps the last line of a file without a final newline", function()
        eq({ "a", "b" }, to_lines("a\nb"))
    end)

    it("keeps empty lines inside the file, and a lone empty line", function()
        eq({ "a", "", "b" }, to_lines("a\n\nb\n"))
        eq({ "" }, to_lines("\n"))
    end)
end)

describe("binary detection", function()
    it("treats text with a NUL byte as binary", function()
        eq(true, diff_view.is_binary("abc\0def"))
    end)

    it("treats ordinary text, including accents and tabs, as text", function()
        eq(false, diff_view.is_binary("héllo\tworld\n"))
    end)
end)

describe("status with copies", function()
    it("keeps the source of a rename on the added file", function()
        eq({
            { status = "A", path = "docs/guide/index.md", from = "docs/index.md" },
            { status = "R", path = "docs/index.md" },
        }, hg.parse_status("A docs/guide/index.md\n  docs/index.md\nR docs/index.md\n"))
    end)

    it("does not attach an indented line to anything but an added file", function()
        eq({ { status = "M", path = "a" } }, hg.parse_status("M a\n  stray\n"))
    end)

    it("copes with spaces in names, and with no output", function()
        eq(
            { { status = "A", path = "my copy.txt", from = "my file.txt" } },
            hg.parse_status("A my copy.txt\n  my file.txt\n")
        )
        eq({}, hg.parse_status(""))
    end)
end)
