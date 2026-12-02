-- Icons for the files pane. Per-filetype icons come from nvim-web-devicons or mini.icons
-- when one is installed; otherwise generic Nerd Font glyphs are used. All functions return
-- (icon, highlight_group); icon is nil when icons are disabled.
local config = require("hg-diff.config")

local M = {}

local GENERIC_FILE = vim.fn.nr2char(0xf016)
local FOLDER_CLOSED = vim.fn.nr2char(0xf07b)
local FOLDER_OPEN = vim.fn.nr2char(0xf07c)

-- nil = not looked up yet, false = no icon plugin available.
local provider = nil

local function resolve_provider()
    if provider == nil then
        local ok, mod = pcall(require, "nvim-web-devicons")
        if ok then
            provider = { kind = "devicons", mod = mod }
        else
            ok, mod = pcall(require, "mini.icons")
            provider = ok and { kind = "mini", mod = mod } or false
        end
    end
    return provider
end

-- Forget the lookup, so an icon plugin that was loaded since is found. Called once per draw.
function M.refresh()
    provider = nil
end

function M.file(name)
    if not config.options.icons then
        return nil
    end

    local p = resolve_provider()
    if p then
        local ok, icon, hl
        if p.kind == "devicons" then
            ok, icon, hl =
                pcall(p.mod.get_icon, name, vim.fn.fnamemodify(name, ":e"), { default = true })
        else
            ok, icon, hl = pcall(p.mod.get, "file", name)
        end
        if ok and icon then
            return icon, hl
        end
    end
    return GENERIC_FILE, "HgDiffFileIcon"
end

-- Directory marker. Without icons it is a plain fold arrow.
function M.directory(open)
    if not config.options.icons then
        return open and "▾" or "▸", "HgDiffDirectory"
    end
    return open and FOLDER_OPEN or FOLDER_CLOSED, "HgDiffDirectory"
end

return M
