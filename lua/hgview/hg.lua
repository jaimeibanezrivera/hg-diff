-- Data layer: runs the hg CLI and returns plain Lua tables. No UI code here.
local M = {}

local function run(root, args)
  local cmd = { "hg", "--cwd", root, "--config", "ui.color=never" }
  vim.list_extend(cmd, args)

  local result = vim.system(cmd, { text = true, env = { HGPLAIN = "1" } }):wait()
  if result.code ~= 0 then
    return nil, vim.trim(result.stderr or "unknown hg error")
  end
  return result.stdout or "", nil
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

-- Files with uncommitted changes in the working copy.
function M.working_files(root)
  local out, err = run(root, { "status" })
  if not out then
    return nil, err
  end
  return parse_status(out), nil
end

-- Files touched by a given revision.
function M.commit_files(root, rev)
  local out, err = run(root, { "status", "--change", tostring(rev) })
  if not out then
    return nil, err
  end
  return parse_status(out), nil
end

-- Graph lines of the log. Each entry is { text = "...", rev = "123" or nil }.
-- Connector lines (like "|") have rev = nil.
function M.log(root, limit)
  local out, err = run(root, {
    "log", "-G", "-l", tostring(limit),
    "-T", "{rev}\t{node|short}\t{desc|firstline}\t{author|user}\t{date|age}\n",
  })
  if not out then
    return nil, err
  end

  local entries = {}
  for line in out:gmatch("[^\n]+") do
    local graph, rev, node, desc, author, age =
      line:match("^(.-)(%d+)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)$")
    if rev then
      local text = string.format("%s%s:%s %s  (%s, %s)", graph, rev, node, desc, author, age)
      table.insert(entries, { text = text, rev = rev })
    else
      -- Connector line such as "|" between commits.
      table.insert(entries, { text = line, rev = nil })
    end
  end
  return entries, nil
end

-- Unified git-style diff. source is { rev = "123" } or {} for the working copy.
-- path is optional and limits the diff to one file.
function M.diff(root, source, path)
  local args = { "diff", "--git" }
  if source.rev then
    vim.list_extend(args, { "-c", tostring(source.rev) })
  end
  if path then
    vim.list_extend(args, { "--", path })
  end
  return run(root, args)
end

return M
