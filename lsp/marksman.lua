--- Git-backed markdown (worktrees, repos). PKM vaults use markdown_oxide.
return {
  root_dir = function(bufnr, on_dir)
    local name = vim.api.nvim_buf_get_name(bufnr)
    if name == '' then
      return
    end
    name = vim.fs.normalize(name)
    local root = vim.fs.root(name, { '.marksman.toml', '.git' })
    if not root then
      return
    end
    if vim.fs.root(root, { '.obsidian', '.moxide.toml' }) then
      return
    end
    on_dir(root)
  end,
}
