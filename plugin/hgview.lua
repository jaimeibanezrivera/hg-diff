if vim.g.loaded_hgview then
    return
end
vim.g.loaded_hgview = true

vim.api.nvim_create_user_command("Hgview", function()
    require("hgview").toggle()
end, { desc = "Toggle the hgview Mercurial view" })
