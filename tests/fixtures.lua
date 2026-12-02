-- Throwaway Mercurial repositories for the tests.
local M = {}

local script = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
    .. "/scripts/make-test-repo.sh"

-- The standard repository from scripts/make-test-repo.sh: four authors, branches, a merge, a
-- rename, every phase, and a working copy with every kind of change.
-- Returns { root = <the repository>, base = <the temporary directory around it>, cleanup = <function> }.
function M.standard_repo()
    local base = vim.fn.tempname()
    local root = base .. "/repo"
    local built = vim.system({ "bash", script, root }, { text = true }):wait()
    assert(built.code == 0, "make-test-repo.sh failed: " .. (built.stderr or ""))
    return {
        root = root,
        base = base,
        cleanup = function()
            vim.fn.delete(base, "rf")
        end,
    }
end

-- An empty repository to fill in: repo.write(path, text), repo.commit(message), repo.hg(...).
-- Returns { root, hg, write, commit, cleanup }.
function M.empty_repo()
    local base = vim.fn.tempname()
    local root = base .. "/repo"
    vim.fn.mkdir(root, "p")
    local repo = { root = root }

    function repo.hg(...)
        local result = vim.system(
            { "hg", ... },
            { cwd = root, env = { HGPLAIN = "1", HGRCPATH = "" }, text = true }
        ):wait()
        assert(
            result.code == 0,
            "hg " .. table.concat({ ... }, " ") .. " failed: " .. (result.stderr or "")
        )
    end

    function repo.write(path, text)
        vim.fn.mkdir(vim.fs.dirname(root .. "/" .. path), "p")
        local handle = assert(io.open(root .. "/" .. path, "wb"))
        handle:write(text)
        handle:close()
    end

    function repo.commit(message)
        repo.hg(
            "commit",
            "-A",
            "-m",
            message,
            "-u",
            "Test <test@example.com>",
            "-d",
            "2024-01-01 12:00 +0000"
        )
    end

    function repo.cleanup()
        vim.fn.delete(base, "rf")
    end

    repo.hg("init")
    return repo
end

return M
