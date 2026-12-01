-- Small helpers for the scratch buffers used by the lazyhg panes.
local M = {}

function M.scratch(filetype)
    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].buftype = "nofile"
    vim.bo[buf].swapfile = false
    if filetype then
        vim.bo[buf].filetype = filetype
    end
    return buf
end

-- Replaces the whole buffer content. The buffer stays read-only for the user.
-- Safe to call from async callbacks: does nothing if the buffer was already wiped.
function M.set_lines(buf, lines)
    if not vim.api.nvim_buf_is_valid(buf) then
        return
    end
    vim.bo[buf].modifiable = true
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modifiable = false
end

return M
