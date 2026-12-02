if vim.g.loaded_hg_diff then
    return
end
if vim.fn.has("nvim-0.10") == 0 then
    vim.notify("hg-diff requires Neovim 0.10 or newer", vim.log.levels.ERROR)
    return
end
vim.g.loaded_hg_diff = true

vim.api.nvim_create_user_command("HgDiff", function()
    require("hg-diff").toggle()
end, { desc = "Toggle the hg-diff Mercurial diff viewer" })
