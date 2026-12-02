-- The changed files as a directory tree, flattened into the nodes that are shown.
-- Pure data in, pure data out: nothing here touches Neovim, which keeps it easy to test.
local M = {}

local function new_dir(name, path)
    return { name = name, path = path, dirs = {}, files = {} }
end

-- Builds { name, path, dirs = { [name] = dir }, files = { { name, path, status } } }
-- from a list of { status, path }.
function M.build(files)
    local root = new_dir("", "")
    for _, file in ipairs(files) do
        local parts = vim.split(file.path, "/", { plain = true })
        local node, dir_path = root, nil
        for i = 1, #parts - 1 do
            dir_path = dir_path and (dir_path .. "/" .. parts[i]) or parts[i]
            node.dirs[parts[i]] = node.dirs[parts[i]] or new_dir(parts[i], dir_path)
            node = node.dirs[parts[i]]
        end
        table.insert(node.files, {
            name = parts[#parts],
            path = file.path,
            status = file.status,
            from = file.from,
        })
    end
    return root
end

-- Folds chains of directories that only contain one directory: src/ui/ instead of src/, ui/.
local function compact(dir)
    while #dir.files == 0 and vim.tbl_count(dir.dirs) == 1 do
        local _, child = next(dir.dirs)
        dir.name = dir.name .. "/" .. child.name
        dir.path = child.path
        dir.dirs, dir.files = child.dirs, child.files
    end
end

-- Case-insensitive, and by exact name when only the case differs, so the order is stable.
local function by_name(a, b)
    local left, right = a.name:lower(), b.name:lower()
    if left ~= right then
        return left < right
    end
    return a.name < b.name
end

-- The nodes in display order: directories first, then files, each sorted by name.
-- A node is { kind = "dir", depth, name, path, collapsed } or
--             { kind = "file", depth, name, path, status, from }  (`from`: the rename source).
-- `collapsed` is a set of directory paths (as shown, after compacting) whose content is hidden.
function M.flatten(root, collapsed)
    local nodes = {}

    local function walk(node, depth)
        local dirs = vim.tbl_values(node.dirs)
        for _, dir in ipairs(dirs) do
            compact(dir)
        end
        table.sort(dirs, by_name)
        for _, dir in ipairs(dirs) do
            local hidden = collapsed[dir.path] and true or false
            table.insert(nodes, {
                kind = "dir",
                depth = depth,
                name = dir.name,
                path = dir.path,
                collapsed = hidden,
            })
            if not hidden then
                walk(dir, depth + 1)
            end
        end

        table.sort(node.files, by_name)
        for _, file in ipairs(node.files) do
            table.insert(nodes, {
                kind = "file",
                depth = depth,
                name = file.name,
                path = file.path,
                status = file.status,
                from = file.from,
            })
        end
    end

    walk(root, 0)
    return nodes
end

-- Shortcut: the display nodes for a list of { status, path }.
function M.nodes(files, collapsed)
    return M.flatten(M.build(files), collapsed or {})
end

return M
