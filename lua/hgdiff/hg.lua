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

-- Parses `hg status` output into { { status = "M", path = "a/b.h" }, ... }.
local function parse_status(stdout)
    local entries = {}
    for line in stdout:gmatch("[^\n]+") do
        local status, path = line:match("^(%S) (.+)$")
        if status then
            table.insert(entries, { status = status, path = path })
        end
    end
    return entries
end

-- Files with uncommitted changes in the working copy. Untracked files are only
-- included when asked for, because finding them is the slow part on big repos.
function M.working_files(root, include_untracked, callback)
    local args = include_untracked and { "status" } or { "status", "-mard" }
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
        run(root, { "status", "--change", tostring(rev) }, function(out, err)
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
        "--config", "ui.graphnodetemplate={graphnode}",
        "--config", "experimental.graphstyle.parent=|",
        "--config", "experimental.graphstyle.grandparent=:",
        "--config", "experimental.graphstyle.missing=~",
        "log", "-G", "-l", tostring(limit),
        "-T", "{rev}\t{author|user}\t{topic}\t{phase}\t{branch}\t{desc|firstline}\n",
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
                    rev = rev, graph = graph, author = author, topic = topic,
                    phase = phase, branch = branch, desc = desc,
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
            "log", "-r", tostring(rev),
            "-T", "{node|short}\t{author}\t{date|isodate}\t{desc}",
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

-- Unified git-style diff. source is { rev = "123" } or {} for the working copy.
-- path is optional and limits the diff to one file.
function M.diff(root, source, path, callback)
    local args = { "diff", "--git" }
    if source.rev then
        vim.list_extend(args, { "-c", tostring(source.rev) })
    end
    if path then
        vim.list_extend(args, { "--", path })
    end
    run(root, args, callback)
end

return M
