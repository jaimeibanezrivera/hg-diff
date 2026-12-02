-- The diff area: the selected file shown side by side, the old version on the left and the new
-- one on the right, in Neovim's own diff mode. Both sides are real buffers, so they keep their
-- syntax highlighting (treesitter, or regex syntax without a parser) and take the diff colours
-- from the colourscheme, like diffview does.
--
-- It always shows one file at a time. Anything that cannot be shown this way (a binary file, a
-- file that is too big, a read error) shows a short message instead.
local hg = require("hg-diff.hg")
local buffers = require("hg-diff.buffers")
local layout = require("hg-diff.layout")

local M = {}

-- Each request gets a number; answers to older requests are ignored.
local latest_request = 0

-- Above this many bytes (both sides together) a file is not shown.
M.MAX_BYTES = 2 * 1024 * 1024

-- Where the two sides of a file come from. row is a files pane row { file, status, from } and
-- source is { rev = "123" } or {} for the working copy. Returns
--   { old = ref|nil, new = ref|nil }
-- where a ref is { rev = "p1(123)" | ".", path = ... } for a file at a revision, or
-- { working = true, path = ... } for the file on disk; nil means that side does not exist
-- (an added file has no old side, a removed or missing file has no new side).
function M.sources(row, source)
    local parent = source.rev and ("p1(" .. source.rev .. ")") or "."
    local new_ref = source.rev and { rev = tostring(source.rev), path = row.file }
        or { working = true, path = row.file }
    local old_ref = { rev = parent, path = row.file }

    local status = row.status
    if status == "A" then
        -- A copy or rename starts from the file it came from.
        old_ref = row.from and { rev = parent, path = row.from } or nil
    elseif status == "?" then
        old_ref = nil
    elseif status == "R" or status == "!" then
        new_ref = nil
    end
    return { old = old_ref, new = new_ref }
end

-- Identifies what is shown, so that showing the same thing again can be skipped.
function M.key(source, row)
    return table.concat(
        { source.rev and tostring(source.rev) or "working copy", row.file, row.status or "" },
        "\0"
    )
end

-- Whether text looks like a binary file.
function M.is_binary(text)
    return text:find("\0", 1, true) ~= nil
end

-- File content as buffer lines: no phantom empty line for the final newline, and no lines at
-- all for an empty file (so diff mode compares against nothing, not against an empty line).
function M.to_lines(text)
    if text == "" then
        return {}
    end
    local lines = vim.split(text, "\n", { plain = true })
    if lines[#lines] == "" then
        table.remove(lines)
    end
    return lines
end

local function in_window(win, fn)
    if win and vim.api.nvim_win_is_valid(win) then
        vim.api.nvim_win_call(win, fn)
    end
end

local function diff_off(session)
    for _, win in ipairs({ session.wins.diff_old, session.wins.diff }) do
        in_window(win, function()
            vim.cmd("diffoff")
            vim.wo.winhighlight = ""
            vim.cmd("setlocal fillchars<")
        end)
    end
end

-- Per-side diff colours. Neovim's own colouring is relative to the window, which reads
-- backwards in a Before/After view (see colors.lua): lines only in Before get the "deleted"
-- colour, and the filler that stands in for missing lines is muted on both sides.
local DIFF_HIGHLIGHT = {
    diff_old = "DiffAdd:HgDiffDiffOnlyBefore,DiffDelete:HgDiffDiffFiller",
    diff = "DiffDelete:HgDiffDiffFiller",
}

-- Highlights a buffer as the given language: treesitter when a parser is installed, regex
-- syntax otherwise. Both are reset first, because the buffers are reused for every file.
local function apply_syntax(buf, filetype)
    pcall(vim.treesitter.stop, buf)
    vim.bo[buf].syntax = "OFF"
    if not filetype or filetype == "" then
        return
    end
    local lang = vim.treesitter.language.get_lang(filetype) or filetype
    if not pcall(vim.treesitter.start, buf, lang) then
        vim.bo[buf].syntax = filetype
    end
end

-- Shows a short message instead of a diff. Also what the area shows while nothing is selected.
function M.show_message(session, text)
    latest_request = latest_request + 1
    session.shown_key = nil
    diff_off(session)
    for _, buf in ipairs({ session.bufs.diff_old, session.bufs.diff }) do
        apply_syntax(buf, nil)
    end
    buffers.set_lines(session.bufs.diff_old, {})
    buffers.set_lines(session.bufs.diff, { text })
    layout.set_title("diff_old", nil)
    layout.set_title("diff", nil)
end

local function side_title(label, ref)
    return label .. " · " .. (ref and ref.path or "(none)")
end

-- Puts both versions in their windows, with their titles, and turns on diff mode.
local function show_split(session, row, spec, old_text, new_text)
    local filetype = vim.filetype.match({ filename = row.file, contents = M.to_lines(new_text) })
        or vim.filetype.match({ filename = row.file })

    diff_off(session)
    buffers.set_lines(session.bufs.diff_old, M.to_lines(old_text))
    buffers.set_lines(session.bufs.diff, M.to_lines(new_text))
    apply_syntax(session.bufs.diff_old, filetype)
    apply_syntax(session.bufs.diff, filetype)
    layout.set_title("diff_old", side_title("Before", spec.old))
    layout.set_title("diff", side_title("After", spec.new))

    for _, pane in ipairs({ "diff_old", "diff" }) do
        in_window(session.wins[pane], function()
            vim.cmd("normal! gg")
            vim.cmd("diffthis")
            vim.wo.winhighlight = DIFF_HIGHLIGHT[pane]
            vim.wo.fillchars = "diff:╱,eob: "
            vim.wo.foldcolumn = "0"
            vim.wo.number = true
            vim.wo.wrap = false
        end)
    end
    -- Start on the first change: "]c" goes to the next one, so it is only used when line 1
    -- is not already part of a change.
    in_window(session.wins.diff, function()
        if vim.fn.diff_hlID(1, 1) == 0 then
            vim.cmd("silent! normal! ]c")
        end
    end)
end

-- Fetches the text of one side; calls back with (text) or (nil, error). A side that does not
-- exist is an empty text.
local function fetch(session, ref, callback)
    if not ref then
        return callback("")
    end
    if ref.working then
        return hg.read_file(session.root, ref.path, callback)
    end
    hg.cat(session.root, ref.rev, ref.path, callback)
end

-- Shows one file of the selected source. row is a files pane row { file, status, from }.
-- With opts.auto the call is skipped when that file is already shown (or being loaded), so a
-- refresh of the file list does not reset the view the user is looking at.
function M.show_file(session, row, opts)
    local key = M.key(session.source, row)
    if opts and opts.auto and session.shown_key == key then
        return
    end
    session.shown_key = key
    latest_request = latest_request + 1
    local request = latest_request
    local spec = M.sources(row, session.source)

    local old_text, new_text, error_message, too_large
    local pending = 2
    local function done()
        pending = pending - 1
        if pending > 0 or session.closed or request ~= latest_request then
            return
        end
        if too_large then
            return M.show_message(session, "File too large to show: " .. row.file)
        end
        if error_message then
            return M.show_message(
                session,
                "Could not read " .. row.file .. ": " .. tostring(error_message)
            )
        end
        if M.is_binary(old_text) or M.is_binary(new_text) then
            return M.show_message(session, "Binary file: " .. row.file)
        end
        if #old_text + #new_text > M.MAX_BYTES then
            return M.show_message(session, "File too large to show: " .. row.file)
        end
        show_split(session, row, spec, old_text, new_text)
        session.shown_key = key
    end

    local function received(set_text)
        return function(text, err)
            set_text(text or "")
            if err == hg.TOO_LARGE then
                too_large = true
            elseif err then
                error_message = error_message or err
            end
            done()
        end
    end
    fetch(
        session,
        spec.old,
        received(function(text)
            old_text = text
        end)
    )
    fetch(
        session,
        spec.new,
        received(function(text)
            new_text = text
        end)
    )
end

return M
