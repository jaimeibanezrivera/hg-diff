local t = require("harness")
local tree = require("hg-diff.tree")

local describe, it, eq = t.describe, t.it, t.eq

local function file(status, path)
    return { status = status, path = path }
end

-- Shows nodes as "depth kind name", e.g. "1 file main.lua", for short expectations.
local function outline(files, collapsed)
    local out = {}
    for _, node in ipairs(tree.nodes(files, collapsed)) do
        table.insert(out, node.depth .. " " .. node.kind .. " " .. node.name)
    end
    return out
end

describe("tree", function()
    it("is empty without files", function()
        eq({}, tree.nodes({}))
    end)

    it("shows a file at the top level", function()
        eq(
            { { kind = "file", depth = 0, name = "a.lua", path = "a.lua", status = "M" } },
            tree.nodes({ file("M", "a.lua") })
        )
    end)

    it("puts directories before files and sorts both without regard to case", function()
        eq(
            {
                "0 dir docs",
                "1 file y.md",
                "0 dir Src",
                "1 file x.lua",
                "0 file A.txt",
                "0 file b.txt",
            },
            outline({
                file("M", "b.txt"),
                file("M", "A.txt"),
                file("M", "Src/x.lua"),
                file("M", "docs/y.md"),
            })
        )
    end)

    it("orders names that only differ in case the same way every time", function()
        eq({ "0 file A.txt", "0 file a.txt" }, outline({ file("M", "a.txt"), file("M", "A.txt") }))
        eq({ "0 file A.txt", "0 file a.txt" }, outline({ file("M", "A.txt"), file("M", "a.txt") }))
    end)

    it("nests files under their directories", function()
        eq({
            "0 dir src",
            "1 dir lib",
            "2 file util.py",
            "1 file main.lua",
        }, outline({ file("M", "src/main.lua"), file("M", "src/lib/util.py") }))
    end)

    it("folds a chain of directories with a single child into one", function()
        eq(
            {
                "0 dir src/components/ui",
                "1 file button.js",
                "1 file card.css",
            },
            outline({
                file("A", "src/components/ui/button.js"),
                file("A", "src/components/ui/card.css"),
            })
        )
    end)

    it("keeps the folded directory's full path", function()
        local nodes = tree.nodes({ file("A", "a/b/c.txt") })
        eq("a/b", nodes[1].name)
        eq("a/b", nodes[1].path)
        eq("a/b/c.txt", nodes[2].path)
    end)

    it("stops folding at a directory that has files of its own", function()
        eq({
            "0 dir src",
            "1 dir lib",
            "2 file util.py",
            "1 file main.lua",
        }, outline({ file("M", "src/lib/util.py"), file("M", "src/main.lua") }))
    end)

    it("stops folding at a directory with more than one subdirectory", function()
        eq({
            "0 dir src",
            "1 dir a",
            "2 file x",
            "1 dir b",
            "2 file y",
        }, outline({ file("M", "src/a/x"), file("M", "src/b/y") }))
    end)

    it("does not fold the top level into a directory that has siblings", function()
        eq(
            { "0 dir docs", "1 file x.md", "0 file top.txt" },
            outline({ file("M", "docs/x.md"), file("M", "top.txt") })
        )
    end)

    it("hides the content of a collapsed directory and says it is collapsed", function()
        local nodes = tree.nodes(
            { file("M", "src/lib/util.py"), file("M", "src/main.lua") },
            { src = true }
        )
        eq(1, #nodes)
        eq("dir", nodes[1].kind)
        eq(true, nodes[1].collapsed)
    end)

    it("collapses a folded directory by its full path", function()
        local files = { file("A", "src/components/ui/button.js"), file("M", "README.md") }
        eq(
            { "0 dir src/components/ui", "0 file README.md" },
            outline(files, { ["src/components/ui"] = true })
        )
    end)

    it("keeps the other directories open when one is collapsed", function()
        local files = { file("M", "a/x.lua"), file("M", "b/y.lua") }
        eq({ "0 dir a", "0 dir b", "1 file y.lua" }, outline(files, { a = true }))
    end)

    it("carries the status of each file", function()
        local nodes = tree.nodes({ file("R", "x/old.txt"), file("A", "x/new.txt") })
        eq({ "A", "R" }, { nodes[2].status, nodes[3].status })
    end)

    it("keeps spaces and leading dots in names", function()
        eq({
            "0 dir .github/workflows",
            "1 file my test.yml",
        }, outline({ file("M", ".github/workflows/my test.yml") }))
    end)

    it("does not change when called twice on the same files", function()
        local files = { file("A", "src/components/ui/button.js"), file("M", "src/main.lua") }
        eq(tree.nodes(files), tree.nodes(files))
    end)
end)
