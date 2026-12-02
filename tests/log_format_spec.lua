local t = require("harness")
local colors = require("hg-diff.colors")
local log_format = require("hg-diff.log_format")

local describe, it, eq, truthy = t.describe, t.it, t.eq, t.truthy

local function commit(fields)
    return vim.tbl_extend("force", {
        rev = "1",
        graph = "o  ",
        author = "alice",
        topic = "",
        phase = "draft",
        branch = "default",
        desc = "message",
    }, fields or {})
end

-- Left columns: revision (3) + gap (2) + author (5) + gap (2) = 12.
local BLANK = string.rep(" ", 12)

local function entries()
    return {
        commit({ rev = "578", graph = "o  ", author = "alice", desc = "top" }),
        commit({
            rev = "577",
            graph = "| o  ",
            author = "bob",
            topic = "search",
            desc = "topic work",
        }),
        { text = "|\\" },
        commit({ rev = "12", graph = "| | o  ", author = "carla", desc = "old" }),
    }
end

local function build(list, width, limit)
    local state = colors.new_state()
    local lines, rows, marks = log_format.build(list or entries(), width or 80, state, limit or 50)
    return lines, rows, marks, state
end

local function marks_on(marks, row)
    return vim.tbl_filter(function(m)
        return m[1] == row
    end, marks)
end

local function has_mark(marks, row, from, to, group)
    for _, m in ipairs(marks_on(marks, row)) do
        if m[2] == from and m[3] == to and m[4] == group then
            return true
        end
    end
    return false
end

describe("log lines", function()
    it("starts with the working copy line, lined up with the graph", function()
        local lines = build()
        eq(BLANK .. "@  Working copy", lines[1])
    end)

    it("shows revision, author, graph and message in that order", function()
        local lines = build()
        eq("578  alice  o  top", lines[2])
    end)

    it("pads the revision and the author to the widest value", function()
        local lines = build()
        eq("12   carla  | | o  old", lines[5])
        truthy(vim.startswith(lines[3], "577  bob    | o  topic work"), lines[3])
    end)

    it("indents connector lines to the graph column", function()
        local lines = build()
        eq(BLANK .. "|\\", lines[4])
    end)

    it("keeps the graph in the same display column when an author has accented letters", function()
        local lines = build({
            commit({ rev = "10", author = "Éva", desc = "x" }),
            commit({ rev = "11", author = "alice", desc = "x" }),
        })
        local function graph_column(line)
            return vim.fn.strdisplaywidth(line:sub(1, line:find("o", 1, true) - 1))
        end
        eq(graph_column(lines[2]), graph_column(lines[3]))
    end)

    it("copes with no commits at all", function()
        local lines, rows = build({})
        eq({ "    @  Working copy" }, lines)
        eq({ [1] = {} }, rows)
    end)
end)

describe("log topic tag", function()
    it("keeps the tag on the right edge", function()
        local lines = build(nil, 80)
        truthy(vim.endswith(lines[3], "[search]"))
        eq(80, vim.fn.strdisplaywidth(lines[3]))
    end)

    it("shortens the message with an ellipsis to make room for the tag", function()
        local lines =
            build({ commit({ rev = "1", topic = "search", desc = string.rep("long ", 20) }) }, 40)
        eq(40, vim.fn.strdisplaywidth(lines[2]))
        truthy(vim.endswith(lines[2], "[search]"))
        truthy(lines[2]:find("…", 1, true), "expected an ellipsis")
    end)

    it("shortens a long message without a tag to the pane width", function()
        local lines = build({ commit({ rev = "1", desc = string.rep("long ", 20) }) }, 30)
        eq(30, vim.fn.strdisplaywidth(lines[2]))
        truthy(vim.endswith(lines[2], "…"))
    end)

    it("does not fail in a very narrow pane", function()
        local lines = build(nil, 4)
        truthy(#lines >= 5)
    end)
end)

describe("log rows", function()
    it("maps the working copy and each commit, and leaves connectors out", function()
        local _, rows = build()
        eq({ [1] = {}, [2] = { rev = "578" }, [3] = { rev = "577" }, [5] = { rev = "12" } }, rows)
    end)

    it("adds a load-more footer when a full page was returned", function()
        local lines, rows = build(nil, 80, 3)
        eq("", lines[#lines - 1])
        eq(log_format.MORE_LABEL, lines[#lines])
        eq({ more = true }, rows[#lines])
    end)

    it("has no footer when there are fewer commits than were asked for", function()
        local lines, rows = build(nil, 80, 50)
        eq(5, #lines)
        eq(nil, rows[6])
    end)
end)

describe("log colours", function()
    it("colours the revision dim", function()
        local _, _, marks = build()
        truthy(has_mark(marks, 2, 0, 3, "HgDiffLogRev"))
    end)

    it("gives the author, the graph node and the tag the same colour", function()
        local _, _, marks, state = build()
        local group = colors.for_commit(state, commit({ topic = "search" }))
        -- Row 3: author "bob" starts after "577" + 2 spaces, the node is at column 14, the tag
        -- is at the right edge.
        truthy(has_mark(marks, 3, 5, 8, group), "author")
        truthy(has_mark(marks, 3, 14, 15, group), "node")
        truthy(has_mark(marks, 3, 80 - #"[search]", 80, group), "tag")
    end)

    it("uses the neutral colour for commits on default", function()
        local _, _, marks = build()
        truthy(has_mark(marks, 2, 5, 10, "HgDiffLogNeutral"), "author")
        truthy(has_mark(marks, 2, 12, 13, "HgDiffLogNeutral"), "node")
    end)

    it("colours the lane of an earlier commit on the rows below it", function()
        local _, _, marks, state = build()
        local topic = colors.for_commit(state, commit({ topic = "search" }))
        -- Row 5 is "12   carla  | | o  old": its first "|" belongs to commit 578 (neutral),
        -- and the second one to the lane opened by the connector, which inherits 578's colour.
        truthy(has_mark(marks, 5, 12, 13, "HgDiffLogNeutral"))
        truthy(has_mark(marks, 5, 14, 15, "HgDiffLogNeutral"))
        truthy(topic ~= "HgDiffLogNeutral")
    end)

    it("makes the working copy line bold", function()
        local lines, _, marks = build()
        truthy(has_mark(marks, 1, 12, #lines[1], "HgDiffLogCurrent"))
    end)

    it("makes the checked-out commit's revision and message bold", function()
        local lines, _, marks = build({ commit({ rev = "7", graph = "@  ", desc = "here" }) })
        truthy(has_mark(marks, 2, 0, 1, "HgDiffLogCurrent"), "revision")
        truthy(has_mark(marks, 2, #"7  alice  @  ", #lines[2], "HgDiffLogCurrent"), "message")
    end)

    it("does not make other commits bold", function()
        local _, _, marks = build()
        for _, m in ipairs(marks) do
            if m[1] > 1 then
                truthy(m[4] ~= "HgDiffLogCurrent", "unexpected bold range " .. vim.inspect(m))
            end
        end
    end)

    it("keeps every range inside its line", function()
        local lines, _, marks = build()
        for _, m in ipairs(marks) do
            truthy(m[2] < m[3] and m[3] <= #lines[m[1]], "range out of bounds: " .. vim.inspect(m))
        end
    end)
end)
