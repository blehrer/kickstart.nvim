-- Hover, definition and references for ledger IDs (PB-001, G03, ...) in markdown
-- and in any source file.
--
-- Config comes from one of:
--   * a ledger-lsp.json / .yaml / .yml / .toml file at the repo root, or
--   * a Lua table here: `init_options = { ledger = { sources = {...}, code = {...} } }`
--     (editor settings replace the file when both exist).
local config_files = { 'ledger-lsp.json', 'ledger-lsp.yaml', 'ledger-lsp.yml', 'ledger-lsp.toml' }

return {
  cmd = { 'ledger-lsp', '--stdio' },
  root_dir = function(bufnr, on_dir)
    local root = vim.fs.root(bufnr, config_files)
    -- With a Lua-table config and no file, anchor on the git root instead.
    local cfg = vim.lsp.config.ledger_lsp
    if not root and cfg and cfg.init_options and cfg.init_options.ledger then
      root = vim.fs.root(bufnr, '.git')
    end
    if root then
      on_dir(root)
    end
  end,
}
