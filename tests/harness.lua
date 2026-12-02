-- A tiny test harness with no dependencies: describe/it, equality checks and a report.
local M = {}

local failures, passed = {}, 0
local current = {}

function M.describe(name, fn)
    table.insert(current, name)
    fn()
    table.remove(current)
end

function M.it(name, fn)
    local label = table.concat(current, " > ") .. " > " .. name
    local ok, err = xpcall(fn, debug.traceback)
    if ok then
        passed = passed + 1
    else
        table.insert(failures, label .. "\n" .. err)
    end
end

function M.eq(expected, actual, message)
    if not vim.deep_equal(expected, actual) then
        error(
            (message and (message .. "\n") or "")
                .. "expected: "
                .. vim.inspect(expected)
                .. "\n  actual: "
                .. vim.inspect(actual),
            2
        )
    end
end

function M.truthy(value, message)
    if not value then
        error(message or "expected a truthy value", 2)
    end
end

-- Runs start(callback) and waits for the callback's arguments, for the async hg functions.
function M.await(start, timeout)
    local done, results = false, nil
    start(function(...)
        results = { ... }
        done = true
    end)
    if not vim.wait(timeout or 5000, function()
        return done
    end, 10) then
        error("timed out waiting for the callback", 2)
    end
    return unpack(results)
end

function M.report()
    for _, failure in ipairs(failures) do
        io.stderr:write("FAIL " .. failure .. "\n\n")
    end
    io.stderr:write(string.format("%d passed, %d failed\n", passed, #failures))
    return #failures == 0 and 0 or 1
end

return M
