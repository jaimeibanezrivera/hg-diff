local t = require("harness")
local describe, it, truthy = t.describe, t.it, t.truthy

describe("checkhealth", function()
    it("runs without raising and reports something", function()
        local reported = 0
        local health = vim.health
        local original = {}
        for _, name in ipairs({ "start", "ok", "warn", "error", "info" }) do
            original[name] = health[name]
            health[name] = function()
                reported = reported + 1
            end
        end
        local ok, err = pcall(require("hg-diff.health").check)
        for name, fn in pairs(original) do
            health[name] = fn
        end
        truthy(ok, tostring(err))
        truthy(reported >= 4, "reported " .. reported .. " lines")
    end)
end)
