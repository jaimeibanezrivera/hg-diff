-- Data layer: runs the hg CLI asynchronously and hands plain Lua data to a callback.
-- Every function takes a callback(result, err) and never blocks the UI.
local M = {}

-- Commit contents never change, so per-revision results are cached.
local cache = {}

-- HGPLAIN turns off user aliases and defaults that would change the output we parse, and
-- HGENCODING keeps it UTF-8 whatever the locale is.
local ENV = { HGPLAIN = "1", HGENCODING = "UTF-8" }

local function run(root, args, callback)
    local cmd = { "hg", "--cwd", root, "--config", "ui.color=never" }
    vim.list_extend(cmd, args)

    local function on_exit(result)
        vim.schedule(function()
            if result.code ~= 0 then
                callback(nil, vim.trim(result.stderr or "unknown hg error"))
            else
                callback(result.stdout or "")
            end
        end)
    end

    -- vim.system throws when hg cannot be started (for example it left the PATH).
    local ok, err = pcall(vim.system, cmd, { text = true, env = ENV }, on_exit)
    if not ok then
        vim.schedule(function()
            callback(nil, "could not run hg: " .. tostring(err))
        end)
    end
end

function M.is_available()
    return vim.fn.executable("hg") == 1
end

local function cached(key, fetch, callback)
    if cache[key] then
        return callback(cache[key])
    end
    fetch(function(value, err)
        if value then
            cache[key] = value
        end
        callback(value, err)
    end)
end

-- Returns the repository root for a path, or nil if it is not inside Mercurial.
function M.root(path)
    return vim.fs.root(path, ".hg")
end

-- Parses `hg status -C` output into { { status = "M", path = "a/b.h" }, ... }.
-- For a copied or renamed file, hg prints the source on the next line, indented; it is kept
-- as `from`: { status = "A", path = "new.h", from = "old.h" }.
function M.parse_status(stdout)
    local entries = {}
    for line in stdout:gmatch("[^\n]+") do
        local status, path = line:match("^(%S) (.+)$")
        if status then
            table.insert(entries, { status = status, path = path })
        else
            local source = line:match("^  (.+)$")
            if source and #entries > 0 and entries[#entries].status == "A" then
                entries[#entries].from = source
            end
        end
    end
    return entries
end
local parse_status = M.parse_status

-- Files with uncommitted changes in the working copy. Untracked files are only
-- included when asked for, because finding them is the slow part on big repos.
function M.working_files(root, include_untracked, callback)
    local args = include_untracked and { "status", "-C" } or { "status", "-mard", "-C" }
    run(root, args, function(out, err)
        if not out then
            return callback(nil, err)
        end
        callback(parse_status(out))
    end)
end

-- Files touched by a given revision.
function M.commit_files(root, rev, callback)
    cached("files:" .. rev, function(done)
        run(root, { "status", "--change", tostring(rev), "-C" }, function(out, err)
            if not out then
                return done(nil, err)
            end
            done(parse_status(out))
        end)
    end, callback)
end

-- Graph of the log. Each entry is either a commit
--   { rev = "731603", graph = "o  ", author = "jaime", topic = "", phase = "draft",
--     branch = "default", desc = "message" }
-- or a plain connector line such as "|" (rev = nil, text = "|").
-- Connector lines are only kept when they carry branch info ("|\\").
function M.log(root, limit, callback)
    run(root, {
        -- The graph is parsed by character, so use the default node and lane characters
        -- even when the user's hgrc changes them.
        "--config",
        "ui.graphnodetemplate={graphnode}",
        "--config",
        "experimental.graphstyle.parent=|",
        "--config",
        "experimental.graphstyle.grandparent=:",
        "--config",
        "experimental.graphstyle.missing=~",
        "log",
        "-G",
        "-l",
        tostring(limit),
        "-T",
        "{rev}\t{author|user}\t{topic}\t{phase}\t{branch}\t{desc|firstline}\n",
    }, function(out, err)
        if not out then
            return callback(nil, err)
        end

        local entries = {}
        for line in out:gmatch("[^\n]+") do
            local graph, rev, author, topic, phase, branch, desc =
                line:match("^(.-)(%d+)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
            if rev then
                table.insert(entries, {
                    rev = rev,
                    graph = graph,
                    author = author,
                    topic = topic,
                    phase = phase,
                    branch = branch,
                    desc = desc,
                })
            elseif not line:match("^[| ]+$") then
                table.insert(entries, { text = line })
            end
        end
        callback(entries)
    end)
end

-- Details of one revision: { node = "1a2b3c4d5e6f", author = "...", date = "...", desc = "..." }.
function M.commit_details(root, rev, callback)
    cached("details:" .. rev, function(done)
        run(root, {
            "log",
            "-r",
            tostring(rev),
            "-T",
            "{node|short}\t{author}\t{date|isodate}\t{desc}",
        }, function(out, err)
            if not out then
                return done(nil, err)
            end
            local node, author, date, desc = out:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
            if not node then
                return done(nil, "unexpected hg log output")
            end
            done({ node = node, author = author, date = date, desc = vim.trim(desc) })
        end)
    end, callback)
end

-- The file name of a "diff --git a/X b/Y" header, given everything after "diff --git ".
-- Both names are usually the same, which makes the split exact even with spaces in the name.
local function git_header_path(rest)
    local length = #rest
    if (length - 5) % 2 == 0 then
        local n = (length - 5) / 2
        if rest:sub(3 + n, 5 + n) == " b/" and rest:sub(3, 2 + n) == rest:sub(6 + n) then
            return rest:sub(3, 2 + n)
        end
    end
    return rest:match("^a/.- b/(.+)$") or rest
end

-- Counts the added and removed lines of each file in a git-format diff:
--   { ["src/a.lua"] = { added = 3, removed = 1 }, ["logo.png"] = { binary = true } }
-- Only lines inside hunks count, so a removed line that reads "-- note" (shown as
-- "--- note") is not mistaken for a file header.
function M.parse_diff_stats(text)
    local stats = {}
    local current, path, in_hunk = nil, nil, false

    for line in vim.gsplit(text, "\n", { plain = true }) do
        if vim.startswith(line, "diff --git ") then
            path = git_header_path(line:sub(#"diff --git " + 1))
            current = { added = 0, removed = 0 }
            stats[path] = current
            in_hunk = false
        elseif current then
            if in_hunk then
                local first = line:sub(1, 1)
                if first == "+" then
                    current.added = current.added + 1
                elseif first == "-" then
                    current.removed = current.removed + 1
                end
            elseif vim.startswith(line, "@@") then
                in_hunk = true
            elseif vim.startswith(line, "rename to ") or vim.startswith(line, "copy to ") then
                -- The header can be ambiguous for a rename, so trust this line instead.
                stats[path] = nil
                path = line:match("^%a+ to (.+)$")
                stats[path] = current
            elseif line == "GIT binary patch" or vim.startswith(line, "Binary file") then
                current.added, current.removed, current.binary = nil, nil, true
            end
        end
    end
    return stats
end

-- Added and removed lines per file for a source ({ rev = "123" } or {} for the working copy).
-- Commits never change, so their stats are cached.
function M.diff_stats(root, source, callback)
    local function fetch(done)
        local args = { "diff", "--git" }
        if source.rev then
            vim.list_extend(args, { "-c", tostring(source.rev) })
        end
        run(root, args, function(out, err)
            if not out then
                return done(nil, err)
            end
            done(M.parse_diff_stats(out))
        end)
    end

    if source.rev then
        cached("stats:" .. source.rev, fetch, callback)
    else
        fetch(callback)
    end
end

-- The content of a file at a revision (a number or a revset such as "p1(5)" or "."), or the
-- error hg gives when the file is not there.
function M.cat(root, rev, path, callback)
    run(root, { "cat", "-r", tostring(rev), "path:" .. path }, callback)
end

-- The largest working copy file that is read; read_file gives M.TOO_LARGE as the error for
-- anything bigger.
M.MAX_FILE_BYTES = 4 * 1024 * 1024
M.TOO_LARGE = "file too large"

-- Reads a file of the working copy without blocking. Line endings are normalised, like the
-- output of `hg cat`.
function M.read_file(root, path, callback)
    local function finish(data, err)
        vim.schedule(function()
            callback(data, err)
        end)
    end

    vim.uv.fs_open(root .. "/" .. path, "r", 438, function(open_err, fd)
        if open_err then
            return finish(nil, open_err)
        end
        vim.uv.fs_fstat(fd, function(stat_err, stat)
            if stat_err or stat.size > M.MAX_FILE_BYTES then
                vim.uv.fs_close(fd)
                return finish(nil, stat_err or M.TOO_LARGE)
            end
            vim.uv.fs_read(fd, stat.size, 0, function(read_err, data)
                vim.uv.fs_close(fd)
                if read_err then
                    return finish(nil, read_err)
                end
                finish((data:gsub("\r\n", "\n")))
            end)
        end)
    end)
end

return M
