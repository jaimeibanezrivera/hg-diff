# hgdiff.nvim

[![test](https://github.com/jaimeibanezrivera/hg-diff/actions/workflows/test.yml/badge.svg)](https://github.com/jaimeibanezrivera/hg-diff/actions/workflows/test.yml)

A read-only [Mercurial](https://www.mercurial-scm.org/) diff viewer for Neovim:
working-copy files, commit log, diff and commit message side by side in a dedicated tab.
It only runs read-only `hg` commands (`status`, `log`, `diff`) and never changes your working
copy or history.

```
┌ Working copy (3)┬ Diff ─────────────────────────┐
│   lua/          │ @@ -1,4 +1,5 @@               │
│ M   foo.lua     │ -old line                     │
├ Commits ────────┤ +new line                     │
│ @ 1234 topic …  ├ Message ──────────────────────┤
│ o 1233 …        │ 1a2b3c4d5e6f  alice  2026-…   │
│                 │ fix: handle empty input       │
└─────────────────┴───────────────────────────────┘
```

- All `hg` calls run asynchronously (`vim.system`), so the UI never blocks.
- Per-revision data is cached; the log is paged and shows topics and authors.
- The commit graph is coloured by lane, with the author and topic tag sharing the commit's colour (see below).
- Changed files are shown as a foldable directory tree with coloured statuses and icons, and
  the added and removed lines (`+12 -3`) of each file and, in total, of each directory.
- Untracked files are scanned lazily and can be toggled on demand.
- Plain splits: normal window movement and other plugins keep working.

## Requirements

- Neovim >= 0.10
- `hg` on your `PATH`

## Installation

[lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  "jaimeibanezrivera/hg-diff",
  cmd = "HgDiff",
  keys = {
    { "<leader>hv", function() require("hgdiff").toggle() end, desc = "Mercurial diff viewer (hgdiff)" },
  },
}
```

## Usage

Run `:HgDiff` (or `require("hgdiff").toggle()`) from inside a Mercurial repository.

| Key     | Pane    | Action                                    |
| ------- | ------- | ----------------------------------------- |
| `<Tab>` | any     | Focus next pane (files → commits → diff → message) |
| `q`     | any     | Close hgdiff                              |
| `<CR>`  | Commits | Show the selected commit's files and diff |
| `<CR>`  | Files   | Show a file's diff, or fold/unfold a directory |
| `u`     | Files   | Toggle untracked files                    |

### Line counts

The Files pane shows `+N -M` at the right edge of each file and the totals on each directory
line (also when it is folded). They come from one extra read-only `hg diff --git`, counted
exactly, and appear a moment after the file list. Details:

- Binary files show `bin` and are left out of the totals.
- A pure rename has no changed lines, so it shows no numbers, just like its diff.
- Untracked and missing files have no diff, so they show no numbers.
- The numbers are re-laid out when you resize the window, as is the commit log.

### Configuration

```lua
require("hgdiff").setup({
  icons = true, -- Nerd Font icons in the files pane; false for plain text
})
```

Per-filetype icons are used when [nvim-web-devicons](https://github.com/nvim-tree/nvim-web-devicons)
or [mini.icons](https://github.com/nvim-mini/mini.icons) is installed. Without either, generic
file and folder glyphs are used, which only need a Nerd Font.

### Commit colours

Each part of a commit line has its own colour:

| Part                          | Colour                                  |
| ----------------------------- | --------------------------------------- |
| Revision                      | dim (`HgdiffLogRev`)                    |
| Author and `[topic]` tag      | same as the commit's graph colour       |
| Graph (nodes, lanes, merges)  | by commit, see below                    |
| Checked-out commit (`@`)      | revision and message in bold (`HgdiffLogCurrent`) |
| Working copy line             | bold (`HgdiffLogCurrent`)               |

The graph colour of a commit, and of the lane it continues on, depends on what it is. The phase
(draft or public) is not coloured: on a feature branch nearly everything is draft, so it says
little, while topics and branches already group commits by purpose.

| Commit                   | Colour                | Highlight group     |
| ------------------------ | --------------------- | ------------------- |
| Topic                    | one colour per topic  | `HgdiffLog<Colour>` |
| Other named branch       | one colour per branch | `HgdiffLog<Colour>` |
| Secret                   | dim grey              | `HgdiffLogSecret`   |
| Anything else (drafts and public commits on `default`) | neutral light grey | `HgdiffLogNeutral` |

Topics and branches take colours from a palette (`HgdiffLogPurple`, `HgdiffLogOrange`, ...)
in the order they first appear, and keep them while hgdiff is open.
Lanes whose commit is not on the loaded page use `HgdiffLogGraph`.

Every colour has a variant for dark and for light backgrounds, chosen from `'background'`, and
they switch when it changes. All groups are defined with `default`, so you can override any of
them in your colourscheme, or in a `ColorScheme` autocommand in your config:

```lua
vim.api.nvim_create_autocmd("ColorScheme", {
  callback = function()
    vim.api.nvim_set_hl(0, "HgdiffLogNeutral", { fg = "#ffffff" })
  end,
})
```

Changing `'background'` itself redefines the colours, so an override has to be applied again
afterwards; running it from `OptionSet` for `background` does that.

### Lua API

```lua
require("hgdiff").open()
require("hgdiff").close()
require("hgdiff").toggle()
```

### Highlights

| Group                 | Default link | Used for                 |
| --------------------- | ------------ | ------------------------ |
| `HgdiffTitleActive`   | `Title`      | Focused pane's winbar    |
| `HgdiffTitleInactive` | `Comment`    | Unfocused panes' winbars |
| `HgdiffStatusModified` / `Added` / `Removed` | `Changed` / `Added` / `Removed` | Status letters in the files pane |
| `HgdiffStatusMissing` | `WarningMsg` | Missing (`!`) files      |
| `HgdiffStatusUntracked` | `Comment`  | Untracked files          |
| `HgdiffDirectory`     | `Directory`  | Directories              |
| `HgdiffDiffAdded` / `HgdiffDiffRemoved` | `Added` / `Removed` | The `+N` and `-N` line counts |
| `HgdiffDiffBinary`    | `Comment`    | `bin`, shown for binary files |
| `HgdiffFileIcon`      | `Normal`     | Generic file icon        |

### Statusline

The panes draw their titles in the winbar. If you use lualine, hide its
statusline there via the buffer filetypes `hgdiff-files`, `hgdiff-log`,
`hgdiff-diff` and `hgdiff-message`:

```lua
require("lualine").setup({
  options = { disabled_filetypes = { statusline = { "hgdiff-files", "hgdiff-log", "hgdiff-diff", "hgdiff-message" } } },
})
```

## Development

```sh
make test               # unit tests and integration tests against a real repository
make test SPEC=graph    # only the specs whose file name contains "graph"
make repo DIR=/tmp/try  # build a small test repository to try hgdiff by hand
```

The tests need Neovim 0.10+ and `hg`, and have no other dependencies. They run on every pull
request; `main` is protected, so changes go in through a pull request. The test repository
(`scripts/make-test-repo.sh`) has four authors, a named branch and a merge, a rename, public,
draft and secret commits, nested directories, and a working copy with modified, added,
removed, missing and untracked files. Set `HGDIFF_TOPIC_EXTENSION` to the path of the evolve
`topic` extension to add topic commits.

## License

MIT
