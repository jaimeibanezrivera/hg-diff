local t = require("harness")
local hg = require("hg-diff.hg")

local describe, it, eq = t.describe, t.it, t.eq

local function parse(lines)
    return hg.parse_diff_stats(table.concat(lines, "\n") .. "\n")
end

describe("diff line counts", function()
    it("is empty for an empty diff", function()
        eq({}, hg.parse_diff_stats(""))
    end)

    it("counts added and removed lines, not context", function()
        eq(
            { ["src/a.lua"] = { added = 2, removed = 1 } },
            parse({
                "diff --git a/src/a.lua b/src/a.lua",
                "--- a/src/a.lua",
                "+++ b/src/a.lua",
                "@@ -1,3 +1,4 @@",
                " keep",
                "-old",
                "+new",
                "+extra",
                " keep",
            })
        )
    end)

    it("adds up several hunks of one file", function()
        eq(
            { ["a.txt"] = { added = 2, removed = 1 } },
            parse({
                "diff --git a/a.txt b/a.txt",
                "--- a/a.txt",
                "+++ b/a.txt",
                "@@ -1,2 +1,3 @@",
                " one",
                "+two",
                "@@ -20,2 +21,2 @@",
                "-old",
                "+new",
            })
        )
    end)

    it("keeps files apart", function()
        eq(
            {
                ["a.txt"] = { added = 1, removed = 0 },
                ["b.txt"] = { added = 0, removed = 1 },
            },
            parse({
                "diff --git a/a.txt b/a.txt",
                "--- a/a.txt",
                "+++ b/a.txt",
                "@@ -1,1 +1,2 @@",
                " x",
                "+y",
                "diff --git a/b.txt b/b.txt",
                "--- a/b.txt",
                "+++ b/b.txt",
                "@@ -1,2 +1,1 @@",
                " x",
                "-y",
            })
        )
    end)

    it("counts new and deleted files", function()
        eq(
            {
                ["new.txt"] = { added = 2, removed = 0 },
                ["gone.txt"] = { added = 0, removed = 2 },
            },
            parse({
                "diff --git a/new.txt b/new.txt",
                "new file mode 100644",
                "--- /dev/null",
                "+++ b/new.txt",
                "@@ -0,0 +1,2 @@",
                "+one",
                "+two",
                "diff --git a/gone.txt b/gone.txt",
                "deleted file mode 100644",
                "--- a/gone.txt",
                "+++ /dev/null",
                "@@ -1,2 +0,0 @@",
                "-x",
                "-y",
            })
        )
    end)

    it(
        "counts a removed line that reads '-- note' (shown as '--- note') and an added '++ x'",
        function()
            eq(
                { ["a.sql"] = { added = 1, removed = 1 } },
                parse({
                    "diff --git a/a.sql b/a.sql",
                    "--- a/a.sql",
                    "+++ b/a.sql",
                    "@@ -1,1 +1,1 @@",
                    "--- note",
                    "+++ x",
                })
            )
        end
    )

    it("ignores the 'no newline' marker", function()
        eq(
            { ["a.txt"] = { added = 1, removed = 1 } },
            parse({
                "diff --git a/a.txt b/a.txt",
                "--- a/a.txt",
                "+++ b/a.txt",
                "@@ -1 +1 @@",
                "-old",
                "\\ No newline at end of file",
                "+new",
                "\\ No newline at end of file",
            })
        )
    end)

    it("marks binary files and gives them no counts", function()
        eq(
            { ["logo.png"] = { binary = true } },
            parse({
                "diff --git a/logo.png b/logo.png",
                "new file mode 100644",
                "GIT binary patch",
                "literal 12",
                "Tc$@vK8hbK$0000000",
                "",
            })
        )
    end)

    it("keeps a file name with spaces whole", function()
        eq(
            { ["docs/my notes.md"] = { added = 1, removed = 0 } },
            parse({
                "diff --git a/docs/my notes.md b/docs/my notes.md",
                "--- a/docs/my notes.md",
                "+++ b/docs/my notes.md",
                "@@ -1,1 +1,2 @@",
                " x",
                "+y",
            })
        )
    end)

    it("splits a header correctly when the name itself contains ' b/'", function()
        eq(
            { ["x b/y.txt"] = { added = 1, removed = 0 } },
            parse({
                "diff --git a/x b/y.txt b/x b/y.txt",
                "--- a/x b/y.txt",
                "+++ b/x b/y.txt",
                "@@ -1,1 +1,2 @@",
                " x",
                "+y",
            })
        )
    end)

    it("files a renamed file under its new name", function()
        eq(
            { ["new name.txt"] = { added = 1, removed = 0 } },
            parse({
                "diff --git a/old name.txt b/new name.txt",
                "similarity index 80%",
                "rename from old name.txt",
                "rename to new name.txt",
                "--- a/old name.txt",
                "+++ b/new name.txt",
                "@@ -1,1 +1,2 @@",
                " x",
                "+y",
            })
        )
    end)

    it("gives a pure rename no changed lines", function()
        eq(
            { ["docs/guide/index.md"] = { added = 0, removed = 0 } },
            parse({
                "diff --git a/docs/index.md b/docs/guide/index.md",
                "rename from docs/index.md",
                "rename to docs/guide/index.md",
            })
        )
    end)

    it("gives an empty new file no changed lines", function()
        eq(
            { ["empty"] = { added = 0, removed = 0 } },
            parse({
                "diff --git a/empty b/empty",
                "new file mode 100644",
            })
        )
    end)
end)
