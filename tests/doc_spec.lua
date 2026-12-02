-- The help file: it builds a tag file, and what it documents still exists.
local t = require("harness")

local describe, it, eq, truthy = t.describe, t.it, t.eq, t.truthy

local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")

describe("doc/hg-diff.txt", function()
    it("generates help tags, including the entry points", function()
        local dir = vim.fn.tempname()
        vim.fn.mkdir(dir, "p")
        vim.fn.writefile(vim.fn.readfile(root .. "/doc/hg-diff.txt"), dir .. "/hg-diff.txt")
        local ok, err = pcall(vim.cmd, "helptags " .. vim.fn.fnameescape(dir))
        truthy(ok, tostring(err))
        local tags = table.concat(vim.fn.readfile(dir .. "/tags"), "\n")
        for _, tag in ipairs({
            "hg-diff.txt",
            "hg-diff",
            ":HgDiff",
            "hg-diff-usage",
            "hg-diff-keys",
            "hg-diff-setup",
        }) do
            truthy(
                tags:find("\n" .. tag .. "\t", 1, true) or tags:find("^" .. vim.pesc(tag) .. "\t"),
                "missing tag " .. tag
            )
        end
        vim.fn.delete(dir, "rf")
    end)

    it("documents the real command, keys, options and highlight groups", function()
        local text = table.concat(vim.fn.readfile(root .. "/doc/hg-diff.txt"), "\n")
        for option in pairs(require("hg-diff.config").options) do
            truthy(text:find("\n" .. option .. "  ", 1, true), "option not documented: " .. option)
        end
        -- Every highlight group the plugin defines is listed, except the generated palette entries.
        local seen = {}
        for _, file in ipairs(vim.fn.glob(root .. "/lua/hg-diff/**/*.lua", false, true)) do
            for _, line in ipairs(vim.fn.readfile(file)) do
                for group in line:gmatch('"(HgDiff%u%a+)"') do
                    seen[group] = true
                end
            end
        end
        local palette = {
            Brown = 1,
            Coral = 1,
            Cyan = 1,
            DarkBlue = 1,
            Generated = 1,
            Gold = 1,
            Indigo = 1,
            Lavender = 1,
            LightBlue = 1,
            Magenta = 1,
            Orange = 1,
            Pink = 1,
            Purple = 1,
            Sky = 1,
            Teal = 1,
            Violet = 1,
        }
        for group in pairs(seen) do
            local colour = group:match("^HgDiffLog(%a+)$")
            if not (colour and palette[colour]) then
                truthy(text:find(group, 1, true), "highlight group not documented: " .. group)
            end
        end
        eq(true, text:find("*:HgDiff*", 1, true) ~= nil)
    end)
end)
