-- Window layout only. Creates a new tab with:
--   left column:  files (top), log (bottom)
--   right side:   diff
local M = {}

function M.create()
  vim.cmd("tabnew")
  local tab = vim.api.nvim_get_current_tabpage()
  local diff = vim.api.nvim_get_current_win()

  -- Left column. "leftabove vsplit" makes the new window the current one.
  vim.cmd("leftabove vsplit")
  local log = vim.api.nvim_get_current_win()

  -- "split" puts the new window above and makes it current: that is the files pane.
  vim.cmd("split")
  local files = vim.api.nvim_get_current_win()

  vim.api.nvim_win_set_width(log, math.floor(vim.o.columns * 0.3))

  return { tab = tab, files = files, log = log, diff = diff }
end

function M.close(tab)
  if vim.api.nvim_tabpage_is_valid(tab) then
    vim.api.nvim_set_current_tabpage(tab)
    vim.cmd("tabclose")
  end
end

return M
