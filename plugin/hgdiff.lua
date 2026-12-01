if vim.g.loaded_hgdiff then
    return
end
vim.g.loaded_hgdiff = true

vim.api.nvim_create_user_command("HgDiff", function()
    require("hgdiff").toggle()
end, { desc = "Toggle the hgdiff Mercurial diff viewer" })
