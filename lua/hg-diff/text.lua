-- Small text helpers shared by the panes. Widths are display widths, not bytes.
local M = {}

-- Shortens text to fit the width, ending with "…" when it is cut.
function M.fit(text, width)
    if vim.fn.strdisplaywidth(text) <= width then
        return text
    end
    return vim.fn.strcharpart(text, 0, math.max(width - 1, 0)) .. "…"
end

-- Pads with spaces up to the width (string.format pads by bytes).
function M.pad(text, width)
    return text .. string.rep(" ", math.max(width - vim.fn.strdisplaywidth(text), 0))
end

return M
