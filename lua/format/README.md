# format

Buffer formatting helpers backing `conform.nvim` in `plugin/format.lua`.

## What goes here

* `policy.lua` reads root `package.json` `lint-staged` rules and `.prettierignore`, matching repo-relative paths via Node `micromatch` (with a Lua glob fallback).
* `deference.lua` builds the `project_ci` formatter (`nx format:write` and `lint-fix`) when `lint-staged` covers a file, and skips auto-formatting when a file is outside project policy.
* `hunks.lua` computes per-hunk `conform` ranges from modified `gitsigns` hunks (formatted bottom-to-top) for `<leader>ff` and format-on-save.
* `markdown.lua` wraps Prettier for markdown (`gq` and `conform`): collapses broken reference-link continuations, wraps tables/fences in `prettier-ignore` for a single-document pass, and defaults to `--prose-wrap preserve` so pandoc GFM HTML stays stable (author line breaks are not reflowed). Set `vim.g.markdown_prose_wrap = 'always'` and optional `vim.g.markdown_print_width` to reflow prose; `vim.g.markdown_tab_width` adjusts list continuation indentation.
* `save_toggle.lua` toggles `vim.g.format_on_save` and `vim.g.editorconfig` together (`<leader>uf`), persisting state to `state/format-on-save` and syncing with Cursor settings when `vim.g.vscode` is set.

## Conventions

* All skip and `project_ci` routing goes through `format_opts(bufnr)` in `plugin/format.lua` (including `gq` via `KickstartFormatexpr`).
* Keep `save_toggle.lua` free of terminal-only plugin dependencies at load time so `cursor/nvim-init.lua` can require it directly.
* Run `NVIM_APPNAME=kickstart.nvim nvim --headless -u init.lua -l test/format/markdown_spec.lua` (or `./test/run.sh`) after changing `markdown.lua`.
