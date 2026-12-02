-- Runs every tests/*_spec.lua. From the repository root:
--   nvim --headless -u NONE -l tests/run.lua
-- An optional argument selects specs by name, e.g. `... -l tests/run.lua graph`.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
package.path = root .. "/tests/?.lua;" .. package.path

local filter = arg and arg[1]
local harness = require("harness")
for _, file in ipairs(vim.fn.glob(root .. "/tests/*_spec.lua", false, true)) do
    if not filter or vim.fs.basename(file):find(filter, 1, true) then
        dofile(file)
    end
end
os.exit(harness.report())
