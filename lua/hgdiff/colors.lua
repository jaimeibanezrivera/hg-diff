-- Colours for the commit log. A commit's whole line is coloured by what it is:
--   topic commits         one colour per topic
--   secret commits        grey
--   draft commits         red
--   public default        green
--   public other branches one colour per branch
-- Topics and branches take colours from a palette in the order they are first seen, and
-- keep them for the rest of the session so loading older commits never reshuffles them.
local M = {}

-- Red, green and grey are reserved for phases, so none of these are close to them.
local PALETTE = {
    { name = "HgdiffLogPurple", fg = "#af5fd7", ctermfg = 141 },
    { name = "HgdiffLogLightBlue", fg = "#87d7ff", ctermfg = 117 },
    { name = "HgdiffLogDarkBlue", fg = "#3a6ea5", ctermfg = 25 },
    { name = "HgdiffLogOrange", fg = "#ff9f1c", ctermfg = 214 },
    { name = "HgdiffLogMagenta", fg = "#d65d9a", ctermfg = 169 },
    { name = "HgdiffLogTeal", fg = "#2ec4b6", ctermfg = 43 },
    { name = "HgdiffLogGold", fg = "#e9c46a", ctermfg = 221 },
    { name = "HgdiffLogBrown", fg = "#bc6c25", ctermfg = 166 },
    { name = "HgdiffLogCyan", fg = "#4cc9f0", ctermfg = 81 },
    { name = "HgdiffLogViolet", fg = "#7b2cbf", ctermfg = 98 },
    { name = "HgdiffLogPink", fg = "#f72585", ctermfg = 205 },
    { name = "HgdiffLogIndigo", fg = "#4361ee", ctermfg = 63 },
    { name = "HgdiffLogLavender", fg = "#c77dff", ctermfg = 177 },
    { name = "HgdiffLogSky", fg = "#00b4d8", ctermfg = 38 },
    { name = "HgdiffLogCoral", fg = "#ee6c4d", ctermfg = 209 },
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

-- Generated colours skip hues that look like red or green, which mean something.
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
    return "HgdiffLogGenerated" .. index
end

-- Defines the highlight groups. Everything uses `default`, so a colourscheme or the user
-- can override any of them.
function M.define()
    local dark = vim.o.background ~= "light"
    local function set(name, fg, ctermfg)
        vim.api.nvim_set_hl(0, name, { fg = fg, ctermfg = ctermfg, default = true })
    end

    set("HgdiffLogSecret", dark and "#7c6f64" or "#000000", dark and 8 or 0)
    set("HgdiffLogDraft", "#e03131", 1)
    set("HgdiffLogPublic", "#2f9e44", 2)

    for _, color in ipairs(PALETTE) do
        set(color.name, color.fg, color.ctermfg)
    end
    for i = 1, GENERATED do
        set(generated_name(i), hsl_to_hex(generated_hue(i), 0.72, 0.55))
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
local function colour_for(state, key)
    if not state.map[key] then
        state.count = state.count + 1
        state.map[key] = palette_group(state.count)
    end
    return state.map[key]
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
        return "HgdiffLogSecret"
    end
    if entry.phase == "draft" then
        return "HgdiffLogDraft"
    end
    if entry.branch == "default" then
        return "HgdiffLogPublic"
    end
    return colour_for(state, "branch:" .. entry.branch)
end

vim.api.nvim_create_autocmd("ColorScheme", {
    group = vim.api.nvim_create_augroup("hgdiff_colors", { clear = true }),
    callback = M.define,
})

return M
