-- Small helpers for the scratch buffers used by the hgdiff panes.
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

-- Replaces the buffer content and colours byte ranges of it in one go.
-- marks are { row, from, to, group }: 1-based row, 0-based byte columns, `to` exclusive.
-- Ranges that run past the end of their line are clipped.
function M.set_marked_lines(buf, namespace, lines, marks)
    if not vim.api.nvim_buf_is_valid(buf) then
        return
    end
    M.set_lines(buf, lines)
    vim.api.nvim_buf_clear_namespace(buf, namespace, 0, -1)
    for _, mark in ipairs(marks) do
        local row, from, to, group = mark[1], mark[2], mark[3], mark[4]
        to = math.min(to, #lines[row])
        if group and from < to then
            vim.api.nvim_buf_set_extmark(buf, namespace, row - 1, from, { end_col = to, hl_group = group })
        end
    end
end

return M
