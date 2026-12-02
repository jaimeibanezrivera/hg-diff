-- User options. Call require("hg-diff").setup({ ... }) to override the defaults.
local M = {}

M.options = {
    -- Show Nerd Font icons in the files pane. Set to false for plain text.
    -- Uses nvim-web-devicons or mini.icons for per-filetype icons when installed.
    icons = true,
}

function M.setup(opts)
    M.options = vim.tbl_deep_extend("force", M.options, opts or {})
end

return M
