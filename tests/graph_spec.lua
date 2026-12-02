local t = require("harness")
local graph = require("hg-diff.graph")

local describe, it, eq = t.describe, t.it, t.eq

-- Ranges are { from, to, group } over bytes, 0-based, `to` exclusive.
local UNKNOWN = "HgDiffLogGraph"

describe("graph lane colouring", function()
    it("colours a node with its commit's group and skips the spaces", function()
        local lanes = graph.new()
        eq({ { 0, 1, "A" } }, lanes:commit("o  ", "A"))
    end)

    it("uses the unknown colour for a lane whose commit is above the loaded page", function()
        local lanes = graph.new()
        eq({ { 0, 1, UNKNOWN }, { 2, 3, "B" } }, lanes:commit("| o  ", "B"))
    end)

    it("keeps the colour of a lane while other commits are drawn on it", function()
        local lanes = graph.new()
        lanes:commit("o  ", "A") -- lane at column 1 is A
        eq({ { 0, 1, "A" }, { 2, 3, "B" } }, lanes:commit("| o  ", "B"))
        eq({ { 0, 1, "A" }, { 2, 3, "B" } }, lanes:commit("| o  ", "B"))
    end)

    it("recolours a lane when a new commit sits on it", function()
        local lanes = graph.new()
        lanes:commit("o  ", "A")
        lanes:commit("o  ", "D")
        eq({ { 0, 1, "D" }, { 2, 3, "E" } }, lanes:commit("| o  ", "E"))
    end)

    it("gives a node and the + and - pieces leading to it the commit's colour", function()
        local lanes = graph.new()
        lanes:commit("o  ", "A")
        eq({ { 0, 1, "A" }, { 2, 7, "C" } }, lanes:commit("| +---o", "C"))
    end)

    it("makes the lane opened by a backslash inherit the colour on its left", function()
        local lanes = graph.new()
        lanes:commit("o  ", "A")
        -- "|\": the "|" and the "\" are both A, so they are one range.
        eq({ { 0, 2, "A" } }, lanes:connector("|\\"))
        -- The lane opened at column 3 is A until a commit sits on it.
        eq({ { 0, 1, "A" }, { 2, 3, "A" }, { 4, 5, "B" } }, lanes:commit("| | o", "B"))
    end)

    it("gives a slash the colour of the lane that folds into the left one", function()
        local lanes = graph.new()
        lanes:commit("o  ", "A")
        lanes:connector("|\\") -- column 3 opens as A
        lanes:commit("| o  ", "B") -- column 3 is now B
        eq({ { 0, 1, "A" }, { 1, 2, "B" } }, lanes:connector("|/"))
    end)

    it("forgets a lane once it has folded away", function()
        local lanes = graph.new()
        lanes:commit("o  ", "A")
        lanes:connector("|\\")
        lanes:commit("| o  ", "B")
        lanes:connector("|/")
        -- Column 3 is gone, so a "|" there is unknown again.
        eq({ { 0, 1, "A" }, { 2, 3, UNKNOWN }, { 4, 5, "C" } }, lanes:commit("| | o", "C"))
    end)

    it("does not fail on characters it does not know", function()
        local lanes = graph.new()
        eq({ { 0, 1, UNKNOWN } }, lanes:connector("~"))
    end)

    it("handles an empty row", function()
        local lanes = graph.new()
        eq({}, lanes:connector(""))
        eq({}, lanes:commit("", "A"))
    end)
end)
