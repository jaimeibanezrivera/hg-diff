-- :checkhealth hg-diff
local M = {}

function M.check()
    local health = vim.health
    health.start("hg-diff")

    if vim.fn.has("nvim-0.10") == 1 then
        local v = vim.version()
        health.ok(string.format("Neovim %d.%d.%d", v.major, v.minor, v.patch))
    else
        health.error("Neovim 0.10 or newer is required")
    end

    local hg = require("hg-diff.hg")
    if hg.is_available() then
        local version = vim.system({ "hg", "--version", "-q" }, { text = true }):wait()
        health.ok(
            vim.split(version.stdout or "", "\n")[1] ~= "" and vim.split(version.stdout, "\n")[1]
                or "hg found"
        )
    else
        health.error(
            "`hg` was not found on your PATH",
            { "Install Mercurial: https://www.mercurial-scm.org/downloads" }
        )
    end

    if vim.uv.cwd() and hg.root(vim.fn.getcwd()) then
        health.ok("the current directory is inside a Mercurial repository")
    else
        health.info(
            "the current directory is not inside a Mercurial repository (run :HgDiff from one)"
        )
    end

    if pcall(require, "nvim-web-devicons") or pcall(require, "mini.icons") then
        health.ok("an icon plugin is installed: per-filetype icons")
    else
        health.info("no icon plugin (nvim-web-devicons or mini.icons): generic icons are used")
    end

    health.info(
        "syntax: treesitter is used when a parser exists for the file, Vim regex syntax otherwise"
    )
end

return M
