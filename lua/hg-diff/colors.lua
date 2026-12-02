-- Colours for the commit log. A commit's author, graph and topic tag are coloured by what it is:
--   topic commits         one colour per topic
--   secret commits        dim grey
--   other branches        one colour per branch
--   everything else       neutral light grey (drafts and public commits on default)
-- The phase (draft or public) is deliberately not coloured: on a feature branch nearly
-- everything is draft, so it says little, and topics and branches already group commits.
-- Topics and branches take colours from a palette in the order they are first seen, and
-- keep them for the rest of the session so loading older commits never reshuffles them.
local M = {}

-- Kept clear of grey, which is reserved for neutral and secret commits. Each colour has a
-- variant for dark and for light backgrounds, all with enough contrast to read as text.
local PALETTE = {
    { name = "HgDiffLogPurple", dark = "#af5fd7", light = "#8e3fb5", ctermfg = 134 },
    { name = "HgDiffLogLightBlue", dark = "#87d7ff", light = "#1976b8", ctermfg = 117 },
    { name = "HgDiffLogDarkBlue", dark = "#5b8fd0", light = "#1d4e89", ctermfg = 68 },
    { name = "HgDiffLogOrange", dark = "#ff9f1c", light = "#b85600", ctermfg = 214 },
    { name = "HgDiffLogMagenta", dark = "#d65d9a", light = "#b02f74", ctermfg = 169 },
    { name = "HgDiffLogTeal", dark = "#2ec4b6", light = "#0f766e", ctermfg = 43 },
    { name = "HgDiffLogGold", dark = "#e9c46a", light = "#7a5f00", ctermfg = 221 },
    { name = "HgDiffLogBrown", dark = "#cf8040", light = "#8c4a0f", ctermfg = 172 },
    { name = "HgDiffLogCyan", dark = "#4cc9f0", light = "#00708f", ctermfg = 81 },
    { name = "HgDiffLogViolet", dark = "#9b6ae0", light = "#5a189a", ctermfg = 98 },
    { name = "HgDiffLogPink", dark = "#f72585", light = "#c9185d", ctermfg = 205 },
    { name = "HgDiffLogIndigo", dark = "#7088f5", light = "#2f3fbf", ctermfg = 69 },
    { name = "HgDiffLogLavender", dark = "#c77dff", light = "#7a52c7", ctermfg = 177 },
    { name = "HgDiffLogSky", dark = "#00b4d8", light = "#006f9c", ctermfg = 38 },
    { name = "HgDiffLogCoral", dark = "#ee6c4d", light = "#c2411f", ctermfg = 209 },
}

-- Extra colours generated after the palette runs out, then everything wraps around.
local GENERATED = 30

local function hsl_to_hex(h, s, l)
    h = h % 360
    local function channel(n)
        local k = (n + h / 30) % 12
        local a = s * math.min(l, 1 - l)
        local c = l - a * math.max(-1, math.min(k - 3, 9 - k, 1))
        return math.floor(c * 255 + 0.5)
    end
    return string.format("#%02x%02x%02x", channel(0), channel(8), channel(4))
end

-- Generated colours skip hues close to red and green, so they stay easy to tell apart.
local function generated_hue(index)
    local hue = (270 + (index - 1) * 47) % 360
    if hue < 20 or hue > 345 then
        hue = (hue + 40) % 360
    end
    if hue > 95 and hue < 150 then
        hue = 155
    end
    return hue
end

local function generated_name(index)
    return "HgDiffLogGenerated" .. index
end

-- Defines the highlight groups for the current 'background'. They use `default`, so a
-- colourscheme or the user can override any of them. With `force` they replace whatever is
-- there, which is needed when 'background' changes under groups that are already defined.
function M.define(force)
    local dark = vim.o.background ~= "light"
    local function set(name, fg, ctermfg)
        vim.api.nvim_set_hl(0, name, { fg = fg, ctermfg = ctermfg, default = not force })
    end

    set("HgDiffLogSecret", dark and "#7c6f64" or "#8a8a8a", 8)
    -- Neutral on purpose: most commits are on default, so they should not stand out.
    set("HgDiffLogNeutral", dark and "#b4b4b4" or "#555555", dark and 250 or 240)
    vim.api.nvim_set_hl(0, "HgDiffLogCurrent", { bold = true, default = true })
    -- Revision numbers, and lanes whose commit is not on the loaded page.
    vim.api.nvim_set_hl(0, "HgDiffLogRev", { link = "Comment", default = true })
    vim.api.nvim_set_hl(0, "HgDiffLogGraph", { link = "Comment", default = true })
    -- Neovim colours a diff relative to each window: a line that only exists on the left is
    -- "added" there, and the filler that stands in for a line the other side has is "deleted".
    -- That reads backwards in a Before/After view, so each side maps them (see views/diff.lua):
    -- a line only in Before is red, a line only in After is green, and filler is just muted.
    vim.api.nvim_set_hl(0, "HgDiffDiffOnlyBefore", { link = "DiffDelete", default = true })
    vim.api.nvim_set_hl(0, "HgDiffDiffFiller", { link = "NonText", default = true })

    for _, color in ipairs(PALETTE) do
        set(color.name, dark and color.dark or color.light, color.ctermfg)
    end
    local lightness = dark and 0.55 or 0.38
    for i = 1, GENERATED do
        set(generated_name(i), hsl_to_hex(generated_hue(i), 0.72, lightness))
    end
end

local function palette_group(index)
    local total = #PALETTE + GENERATED
    index = (index - 1) % total + 1
    if PALETTE[index] then
        return PALETTE[index].name
    end
    return generated_name(index - #PALETTE)
end

-- state is { map = {}, count = 0 }, kept for the session.
local function colour_for(bucket, key)
    if not bucket.map[key] then
        bucket.count = bucket.count + 1
        bucket.map[key] = palette_group(bucket.count)
    end
    return bucket.map[key]
end

function M.new_state()
    return { map = {}, count = 0 }
end

-- Highlight group for a log entry { topic, phase, branch }.
function M.for_commit(state, entry)
    if entry.topic ~= "" then
        return colour_for(state, "topic:" .. entry.topic)
    end
    if entry.phase == "secret" then
        return "HgDiffLogSecret"
    end
    if entry.branch == "default" then
        return "HgDiffLogNeutral"
    end
    return colour_for(state, "branch:" .. entry.branch)
end

local augroup = vim.api.nvim_create_augroup("hg_diff_colors", { clear = true })
vim.api.nvim_create_autocmd("ColorScheme", {
    group = augroup,
    callback = function()
        M.define()
    end,
})
-- A colour that was overridden has to be overridden again after this, as with any
-- colourscheme change.
vim.api.nvim_create_autocmd("OptionSet", {
    group = augroup,
    pattern = "background",
    callback = function()
        M.define(true)
    end,
})

return M
