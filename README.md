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

I wanted something simple for Mercurial: a graph I can actually read, topics and authors next to
every commit, and a quick way to jump from one commit to the next and read what changed.

[diffview.nvim](https://github.com/sindrets/diffview.nvim) works with Mercurial and is a great
tool, and if it already does everything you need, keep using it. hgdiff is the small, focused
version of one thing I use all the time:

- **A real commit graph.** Branches, merges and topic stacks are drawn as lanes and coloured by
  topic, so you see how the history is shaped. Diffview lists Mercurial history as a flat list in
  date order.
- **Everything in one tab.** The working copy is the first line of the log, so reviewing what you
  are about to commit and browsing older commits is the same view.
- **Read-only.** It only runs `hg` commands that read, so it is always safe to open.

### Speed

I timed both on a repository of 5,000 commits and 5,000 files (Mercurial 7.0.1, Neovim 0.12.4):
how long until the first side-by-side diff is on screen. Median of five runs.

| What                                       | hgdiff  | diffview |
| ------------------------------------------ | ------- | -------- |
| Open on a working copy with changes        | 0.46 s  | 1.8 s    |
| Open the history, first commit's diff      | 0.8 s   | 1.5 s    |
| Move to another commit (average of ten)    | 0.52 s  | **0.26 s** |

So hgdiff opens faster, but **diffview is faster at moving between commits**: hgdiff asks `hg`
for a commit's file list and then for the file, one after the other, and on this machine each
`hg` call takes about 0.2 s just to start. Your numbers will differ with your repository and your
machine, and a small repository makes both feel instant.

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
