local t = require("harness")
local colors = require("hg-diff.colors")

local describe, it, eq, truthy = t.describe, t.it, t.eq, t.truthy

local function entry(fields)
    return vim.tbl_extend(
        "force",
        { topic = "", phase = "draft", branch = "default" },
        fields or {}
    )
end

describe("commit colours", function()
    it("uses the neutral colour for commits on default, whatever their phase", function()
        local state = colors.new_state()
        eq("HgDiffLogNeutral", colors.for_commit(state, entry({ phase = "draft" })))
        eq("HgDiffLogNeutral", colors.for_commit(state, entry({ phase = "public" })))
    end)

    it("uses the secret colour for secret commits", function()
        eq("HgDiffLogSecret", colors.for_commit(colors.new_state(), entry({ phase = "secret" })))
    end)

    it("gives each topic its own colour and keeps it", function()
        local state = colors.new_state()
        local a = colors.for_commit(state, entry({ topic = "search" }))
        local b = colors.for_commit(state, entry({ topic = "dark-mode" }))
        truthy(a ~= b, "different topics should differ")
        eq(a, colors.for_commit(state, entry({ topic = "search" })))
        eq(b, colors.for_commit(state, entry({ topic = "dark-mode" })))
    end)

    it("colours another branch, but a topic wins over the branch", function()
        local state = colors.new_state()
        local branch = colors.for_commit(state, entry({ branch = "stable" }))
        truthy(branch ~= "HgDiffLogNeutral")
        local topic = colors.for_commit(state, entry({ branch = "stable", topic = "search" }))
        truthy(topic ~= branch)
    end)

    it("does not colour the draft phase", function()
        local state = colors.new_state()
        eq(
            colors.for_commit(state, entry({ topic = "t", phase = "draft" })),
            colors.for_commit(state, entry({ topic = "t", phase = "public" }))
        )
    end)

    it("keeps handing out colours when there are more topics than colours", function()
        local state = colors.new_state()
        for i = 1, 80 do
            local group = colors.for_commit(state, entry({ topic = "t" .. i }))
            truthy(group:match("^HgDiffLog"), "expected a HgDiffLog group, got " .. tostring(group))
        end
    end)

    it("defines every group it hands out, for both backgrounds", function()
        for _, background in ipairs({ "dark", "light" }) do
            vim.o.background = background
            colors.define(true)
            local state = colors.new_state()
            for i = 1, 60 do
                local group = colors.for_commit(state, entry({ topic = "t" .. i }))
                truthy(
                    vim.api.nvim_get_hl(0, { name = group }).fg,
                    group .. " has no colour on a " .. background .. " background"
                )
            end
        end
    end)

    it("uses different palette colours on light and dark backgrounds", function()
        vim.o.background = "dark"
        colors.define(true)
        local dark = vim.api.nvim_get_hl(0, { name = "HgDiffLogPurple" }).fg
        vim.o.background = "light"
        colors.define(true)
        local light = vim.api.nvim_get_hl(0, { name = "HgDiffLogPurple" }).fg
        truthy(dark ~= light)
        vim.o.background = "dark"
    end)
end)
