-- Integration tests: build the repository from scripts/make-test-repo.sh and check the
-- real hg output that hgdiff parses.
local t = require("harness")
local hg = require("hgdiff.hg")

local describe, it, eq, truthy, await = t.describe, t.it, t.eq, t.truthy, t.await

if not hg.is_available() then
    io.stderr:write("skipping hg_spec: hg is not installed\n")
    return
end

local script = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h") .. "/scripts/make-test-repo.sh"
local base = vim.fn.tempname()
local root = base .. "/repo"
local built = vim.system({ "bash", script, root }, { text = true }):wait()
assert(built.code == 0, "make-test-repo.sh failed: " .. (built.stderr or ""))

local function by_path(files)
    table.sort(files, function(a, b)
        return a.path < b.path
    end)
    return files
end

local function commits(entries)
    return vim.tbl_filter(function(e)
        return e.rev ~= nil
    end, entries)
end

describe("hg.root", function()
    it("finds the repository from a subdirectory", function()
        eq(root, hg.root(root .. "/src/lib"))
    end)

    it("returns nil outside a repository", function()
        eq(nil, hg.root(base))
    end)
end)

describe("working copy files", function()
    it("lists modified, added, removed and missing files, without untracked ones", function()
        local files = await(function(cb)
            hg.working_files(root, false, cb)
        end)
        -- Sorted by path, byte by byte, so "Makefile" comes before "docs".
        eq({
            { status = "!", path = "Makefile" },
            { status = "R", path = "docs/guide/index.md" },
            { status = "M", path = "docs/my notes.md" },
            { status = "A", path = "src/lib/added.lua" },
            { status = "M", path = "src/main.lua" },
        }, by_path(files))
    end)

    it("includes untracked files, in directories too, when asked", function()
        local files = await(function(cb)
            hg.working_files(root, true, cb)
        end)
        local untracked = vim.tbl_map(function(f)
            return f.path
        end, vim.tbl_filter(function(f)
            return f.status == "?"
        end, files))
        table.sort(untracked)
        eq({ "notes.txt", "scratch/tmp/a.json" }, untracked)
    end)

    it("keeps paths with spaces whole", function()
        local files = await(function(cb)
            hg.working_files(root, false, cb)
        end)
        local paths = vim.tbl_map(function(f)
            return f.path
        end, files)
        truthy(vim.tbl_contains(paths, "docs/my notes.md"))
    end)
end)

describe("commit files", function()
    it("lists what a commit touched", function()
        local files = await(function(cb)
            hg.commit_files(root, 1, cb)
        end)
        eq({
            { status = "A", path = "src/components/ui/button.js" },
            { status = "A", path = "src/components/ui/card.css" },
            { status = "M", path = "src/main.lua" },
        }, by_path(files))
    end)

    it("shows a rename as an added and a removed file", function()
        local files = await(function(cb)
            hg.commit_files(root, 2, cb)
        end)
        eq({
            { status = "A", path = "docs/guide/index.md" },
            { status = "R", path = "docs/index.md" },
        }, by_path(files))
    end)

    it("reports an unknown revision as an error", function()
        local files, err = await(function(cb)
            hg.commit_files(root, 999, cb)
        end)
        eq(nil, files)
        truthy(type(err) == "string" and err ~= "")
    end)
end)

describe("log", function()
    local entries = await(function(cb)
        hg.log(root, 50, cb)
    end)

    it("lists every commit, newest first", function()
        local revs = vim.tbl_map(function(e)
            return e.rev
        end, commits(entries))
        eq({ "6", "5", "4", "3", "2", "1", "0" }, revs)
    end)

    it("reads author, phase, branch and message", function()
        local tip = commits(entries)[1]
        eq("dmitri", tip.author)
        eq("secret", tip.phase)
        eq("default", tip.branch)
        eq("add extra", tip.desc)
        eq("", tip.topic)
    end)

    it("reads phases and the named branch", function()
        local by_rev = {}
        for _, e in ipairs(commits(entries)) do
            by_rev[e.rev] = e
        end
        eq("public", by_rev["4"].phase)
        eq("draft", by_rev["5"].phase)
        eq("stable", by_rev["3"].branch)
    end)

    it("keeps the graph prefix separate from the revision", function()
        local first = commits(entries)[1]
        eq("@", first.graph:match("[o@x*]"))
        for _, e in ipairs(commits(entries)) do
            truthy(not e.graph:find("%d"), "graph must not contain digits: " .. e.graph)
        end
    end)

    it("keeps connector lines for the merge and drops plain ones", function()
        local connectors = vim.tbl_filter(function(e)
            return e.text ~= nil
        end, entries)
        truthy(#connectors >= 2, "a merge needs at least a fork and a join connector")
        for _, c in ipairs(connectors) do
            truthy(not c.text:match("^[| ]+$"), "plain lane lines should be dropped: " .. c.text)
        end
    end)

    it("honours the limit", function()
        local two = await(function(cb)
            hg.log(root, 2, cb)
        end)
        eq(2, #commits(two))
    end)
end)

describe("commit details", function()
    it("returns node, author, date and message", function()
        local details = await(function(cb)
            hg.commit_details(root, 5, cb)
        end)
        truthy(details.node:match("^%x+$") and #details.node == 12, "short node: " .. details.node)
        eq("Dmitri Volkov <dmitri@example.com>", details.author)
        eq("2024-01-06 12:00 +0000", details.date)
        eq("merge stable into default", details.desc)
    end)
end)

describe("diff", function()
    it("shows the working copy diff in git format", function()
        local out = await(function(cb)
            hg.diff(root, {}, nil, cb)
        end)
        truthy(out:find("diff --git a/src/main.lua b/src/main.lua", 1, true))
        truthy(out:find("+print('changed')", 1, true))
    end)

    it("limits the diff to one file, including paths with spaces", function()
        local out = await(function(cb)
            hg.diff(root, {}, "docs/my notes.md", cb)
        end)
        truthy(out:find("docs/my notes.md", 1, true))
        truthy(not out:find("src/main.lua", 1, true))
    end)

    it("shows a commit's diff for one file", function()
        local out = await(function(cb)
            hg.diff(root, { rev = "1" }, "src/components/ui/button.js", cb)
        end)
        truthy(out:find("+button", 1, true))
    end)
end)

describe("diff stats", function()
    it("counts what a commit changed, per file", function()
        local stats = await(function(cb)
            hg.diff_stats(root, { rev = "1" }, cb)
        end)
        eq({
            ["src/components/ui/button.js"] = { added = 1, removed = 0 },
            ["src/components/ui/card.css"] = { added = 1, removed = 0 },
            ["src/main.lua"] = { added = 1, removed = 0 },
        }, stats)
    end)

    it("counts the working copy, including removed files and leaving out missing ones", function()
        local stats = await(function(cb)
            hg.diff_stats(root, {}, cb)
        end)
        eq({
            ["docs/guide/index.md"] = { added = 0, removed = 1 },
            ["docs/my notes.md"] = { added = 1, removed = 0 },
            ["src/lib/added.lua"] = { added = 1, removed = 0 },
            ["src/main.lua"] = { added = 1, removed = 0 },
        }, stats)
    end)

    it("gives a rename no changed lines, under the new name", function()
        local stats = await(function(cb)
            hg.diff_stats(root, { rev = "2" }, cb)
        end)
        eq({ ["docs/guide/index.md"] = { added = 0, removed = 0 } }, stats)
    end)

    it("gives the same answer when a commit is asked for twice", function()
        local first = await(function(cb)
            hg.diff_stats(root, { rev = "1" }, cb)
        end)
        local second = await(function(cb)
            hg.diff_stats(root, { rev = "1" }, cb)
        end)
        eq(first, second)
    end)

    it("reports an unknown revision as an error", function()
        local stats, err = await(function(cb)
            hg.diff_stats(root, { rev = "999" }, cb)
        end)
        eq(nil, stats)
        truthy(type(err) == "string" and err ~= "")
    end)
end)

describe("failures", function()
    it("returns a message instead of throwing when the directory is not a repository", function()
        local out, err = await(function(cb)
            hg.diff(base, {}, nil, cb)
        end)
        eq(nil, out)
        truthy(type(err) == "string" and err ~= "")
    end)
end)

vim.fn.delete(base, "rf")
