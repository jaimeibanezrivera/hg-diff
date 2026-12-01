if vim.g.loaded_lazyhg then
    return
end
vim.g.loaded_lazyhg = true

vim.api.nvim_create_user_command("LazyHg", function()
    require("lazyhg").toggle()
end, { desc = "Toggle the lazyhg Mercurial view" })
