# config

Core editor settings, keymaps, LSP wiring, and UI helpers loaded from `init.lua` and `plugin/*.lua`.

## What goes here

* `options.lua`, `keymaps.lua`, `autocmds.lua`, `ui2.lua`, `exrc.lua`, `statusline.lua`, and `logs.lua` run unconditionally during terminal startup from `init.lua`.
* `lsp.lua`, `lsp_panels.lua`, `lsp_switcher.lua`, and `hover.lua` configure `vim.lsp.config`, `mason-lspconfig`, the `<A-1>` doc/symbol splits, buffer LSP toggling (`<leader>uL` / `:LspSwitch`), and workspace symbols via Snacks (`<leader>sl`).
* `code_actions/` merges LSP code actions with local Treesitter providers (`java_sql.lua`) behind `<leader>ca`.
* `ui_toggle.lua`, `gutter.lua`, `notifications.lua`, `gitbrowse.lua`, `changelist.lua` (`<leader>su`), `git_delta.lua` (revision-range → shared `git_delta` picker; `<S-CR>` on git log/status/stash/branches; `<C-S-CR>` status vs merge-base), `git_delta_hints.lua` (preview/list border footers for those pickers), `codereview_delta.lua` (same `<S-CR>` on CodeReview commit/file pickers), `changelist_preview.lua` (hunks vs full file; `<A-v>`), `changelist_overlay.lua` (branch delta vs changelist base, `<leader>uu`, auto on when opening from picker in hunks preview), `gf.lua`, `dial.lua`, and `terminal_alt.lua` hold small focused helpers called by plugin files.
* `buf_path.lua` resolves `oil://` (and other virtual buffer names) to filesystem paths; `snacks_git_path.lua` applies that to Snacks git pickers after `Snacks.setup` (loaded from `plugin/30-snacks.lua`).
* `cursor.lua` is the early-return profile when `init.lua` runs under `vim.g.vscode`.

## Conventions

* Do not call `vim.pack.add` inside `lua/config/`; plugin declarations belong in `plugin/*.lua`.
* Modules required by Cursor (`keymaps.lua`, `dial.lua`) must guard terminal-only bindings with `if not vim.g.vscode`.
* Use `require('config.terminal_alt').set` when binding `<A-digit>` keys so macOS US Option characters (`¡`, `™`, etc.) are mapped alongside Meta.
