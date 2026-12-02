# hgdiff.nvim

See what changed in your Mercurial repository, without leaving Neovim: your changed files, your
recent commits, and a side-by-side diff with proper syntax highlighting.

```
┌ Working copy (3)┬ Before · lua/foo.lua ─┬ After · lua/foo.lua ──┐
│   lua/          │ local x = 1           │ local x = 2           │
│ M   foo.lua  +1 │ print(x)              │ print(x)              │
├ Commits ────────┼───────────────────────┴───────────────────────┤
│ @ 1234 topic …  │ Message ──────────────────────────────────────│
│ o 1233 …        │ 1a2b3c4d5e6f  alice  2026-…                   │
│                 │ fix: handle empty input                       │
└─────────────────┴───────────────────────────────────────────────┘
```


## Why this exists

I use Mercurial, and I wanted what git users get from tools like
[diffview.nvim](https://github.com/sindrets/diffview.nvim): click a commit, see its files, and read
each change side by side in real, highlighted code, not as a wall of red and green text. Almost every
Neovim diff tool is built for git. For Mercurial they either don't work, or they treat it as an
afterthought and miss the things you actually use every day.

hgdiff is built around how Mercurial works:

- **Topics, branches and phases.** The commit log shows each commit's topic and author, and
  colours the graph by topic and branch, so a stack of topic commits is easy to follow.
- **Renames.** A renamed file is compared with the file it came from, so you see what really
  changed, not "one file deleted, one file added".
- **Merges.** A merge commit is shown against its first parent.
- **The working copy** is the first entry in the list, with modified, added, removed, missing and
  untracked files, so you can review what you are about to commit.
- **It never changes anything.** hgdiff only reads. It can't commit, update, revert or rewrite
  history, so it is always safe to open.

If you use git, use diffview.nvim: it does a lot more. hgdiff is small on purpose, and it is
for people who use Mercurial.

## Requirements

- Neovim 0.10 or newer
- `hg` on your `PATH`
- A window of at least 80 columns by 18 lines

## Installation

There is nothing to configure: install it, then run `:HgDiff` inside a Mercurial repository.

[lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{ "jaimeibanezrivera/hg-diff", cmd = "HgDiff" }
```

To open it with a key as well:

```lua
{
  "jaimeibanezrivera/hg-diff",
  cmd = "HgDiff",
  keys = { { "<leader>hd", "<cmd>HgDiff<cr>", desc = "Mercurial diff viewer" } },
}
```

Other plugin managers (no `setup()` call needed):

```vim
Plug 'jaimeibanezrivera/hg-diff'                    " vim-plug
```

```lua
use "jaimeibanezrivera/hg-diff"                     -- packer.nvim
vim.pack.add({ "https://github.com/jaimeibanezrivera/hg-diff" })  -- Neovim 0.12+
```

If something doesn't work, run `:checkhealth hgdiff`. It tells you whether `hg` was found and
whether you are inside a repository.

## Using it

Run `:HgDiff` from inside a repository. Run it again, or press `q`, to close it.

You start on the working copy, with its first changed file already open. Pick another file in the
list on the left, or pick a commit from the log below it to see that commit instead.

| Key     | Where   | What it does                                   |
| ------- | ------- | ---------------------------------------------- |
| `<Tab>` | anywhere | Move to the next pane                         |
| `<CR>`  | Commits | Show this commit's files (the first one opens) |
| `<CR>`  | Files   | Open this file, or fold/unfold a folder        |
| `u`     | Files   | Show or hide untracked files                   |
| `R`     | Files   | Reload everything                              |
| `q`     | anywhere | Close hgdiff                                  |

In the diff, the old version is on the left and the new one on the right. Use `]c` and `[c` to jump
between changes, and `zo` / `zc` to open and close the folded unchanged parts. Next to each file you
see how many lines it added and removed, and each folder shows the total.

Good to know:

- A file that is too large (over about 2 MB), binary, or unreadable shows a short message instead of
  a diff.
- Syntax highlighting uses treesitter when you have a parser for the language, and Vim's regular
  syntax files otherwise.
- The window must be at least 80x18, or hgdiff tells you it is too small.

## Settings

All optional. Put this in your config if you want to change something:

```lua
require("hgdiff").setup({
  icons = true, -- Nerd Font icons next to files; set to false for plain text
})
```

If you have [nvim-web-devicons](https://github.com/nvim-tree/nvim-web-devicons) or
[mini.icons](https://github.com/nvim-mini/mini.icons), each file type gets its own icon. Without a
Nerd Font, set `icons = false`.

<details>
<summary>Colours and other customisation</summary>

The commit graph is coloured by what each commit belongs to: one colour per topic, one per named
branch, grey for secret commits and a neutral light grey for everything else. The author and the
`[topic]` tag use the same colour as their commit. The colours work on dark and light backgrounds
and switch with `'background'`.

To change a colour, set the highlight group in a `ColorScheme` autocommand:

```lua
vim.api.nvim_create_autocmd("ColorScheme", {
  callback = function()
    vim.api.nvim_set_hl(0, "HgdiffLogNeutral", { fg = "#ffffff" })
  end,
})
```

| Group                       | What it colours                           |
| --------------------------- | ----------------------------------------- |
| `HgdiffLogNeutral`          | commits that belong to no topic or branch |
| `HgdiffLogSecret`           | secret commits                            |
| `HgdiffLogRev`              | revision numbers                          |
| `HgdiffLogCurrent`          | the checked-out commit and working copy   |
| `HgdiffLogPurple`, `HgdiffLogOrange`, ... | the palette for topics and branches |
| `HgdiffTitleActive` / `HgdiffTitleInactive` | pane titles               |
| `HgdiffStatusModified` / `Added` / `Removed` / `Missing` / `Untracked` | file status letters |
| `HgdiffDiffAdded` / `HgdiffDiffRemoved` | the `+N` and `-N` counts        |
| `HgdiffDirectory`           | folders in the file list                  |

The side-by-side diff uses your colourscheme's own `Diff*` colours.

**lualine:** hgdiff draws titles at the top of each pane, so you probably want no statusline there:

```lua
require("lualine").setup({
  options = { disabled_filetypes = { statusline = { "hgdiff-files", "hgdiff-log", "hgdiff-diff", "hgdiff-message" } } },
})
```

From Lua you can also call `require("hgdiff").open()`, `.close()` and `.toggle()`.

</details>

## License

MIT
