# hgview.nvim

A lazygit-style [Mercurial](https://www.mercurial-scm.org/) view for Neovim:
working-copy files, commit log and diff side by side in a dedicated tab.

```
┌ Files ──────────┬ Diff ─────────────────────────┐
│ M lua/foo.lua   │ @@ -1,4 +1,5 @@               │
│ A lua/bar.lua   │ -old line                     │
├ Commits ────────┤ +new line                     │
│ @ 1234 topic …  │                               │
│ o 1233 …        │                               │
└─────────────────┴───────────────────────────────┘
```

- All `hg` calls run asynchronously (`vim.system`), so the UI never blocks.
- Per-revision data is cached; the log is paged and shows topics and authors.
- Untracked files are scanned lazily and can be toggled on demand.
- Plain splits: normal window movement and other plugins keep working.

## Requirements

- Neovim >= 0.10
- `hg` on your `PATH`

## Installation

[lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  "<user>/hgview.nvim",
  cmd = "Hgview",
  keys = {
    { "<leader>hv", function() require("hgview").toggle() end, desc = "Mercurial view (hgview)" },
  },
}
```

## Usage

Run `:Hgview` (or `require("hgview").toggle()`) from inside a Mercurial repository.

| Key     | Pane    | Action                                    |
| ------- | ------- | ----------------------------------------- |
| `<Tab>` | any     | Focus next pane (files → commits → diff)  |
| `q`     | any     | Close hgview                              |
| `<CR>`  | Commits | Show the selected commit's files and diff |
| `<CR>`  | Files   | Show the diff for the selected file       |
| `u`     | Files   | Toggle untracked files                    |

### Lua API

```lua
require("hgview").open()
require("hgview").close()
require("hgview").toggle()
```

### Highlights

| Group                 | Default link | Used for                 |
| --------------------- | ------------ | ------------------------ |
| `HgviewTitleActive`   | `Title`      | Focused pane's winbar    |
| `HgviewTitleInactive` | `Comment`    | Unfocused panes' winbars |

### Statusline

The panes draw their titles in the winbar. If you use lualine, hide its
statusline there via the buffer filetypes `hgview-files`, `hgview-log` and
`hgview-diff`:

```lua
require("lualine").setup({
  options = { disabled_filetypes = { statusline = { "hgview-files", "hgview-log", "hgview-diff" } } },
})
```

## License

MIT
