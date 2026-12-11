local M = {}

function M.read_json(path)
  if vim.fn.filereadable(path) ~= 1 then
    return nil
  end
  local ok, decoded = pcall(vim.fn.json_decode, table.concat(vim.fn.readfile(path), '\n'))
  if not ok or type(decoded) ~= 'table' then
    return nil
  end
  return decoded
end

local MANIFESTS = {
  { kind = 'node', paths = { 'package.json' } },
  { kind = 'gradle', paths = { 'build.gradle.kts', 'build.gradle' } },
  { kind = 'python', paths = { 'pyproject.toml', 'requirements.txt', 'setup.py' } },
  { kind = 'go', paths = { 'go.mod' } },
  { kind = 'rust', paths = { 'Cargo.toml' } },
}

function M.mason_bin(name)
  local bin = vim.fn.stdpath('data') .. '/mason/bin/' .. name
  if vim.fn.executable(bin) == 1 then
    return bin
  end
  if vim.fn.executable(name) == 1 then
    return vim.fn.exepath(name)
  end
  return bin
end

local function git_toplevel_dir(dir)
  dir = vim.fn.fnamemodify(dir, ':p')
  if vim.fn.isdirectory(dir) ~= 1 then
    dir = vim.fn.fnamemodify(dir, ':h')
  end
  local result = vim.system({ 'git', '-C', dir, 'rev-parse', '--show-toplevel' }, { text = true }):wait()
  if result.code ~= 0 then
    return nil
  end
  return vim.trim(result.stdout)
end

local function real_file_path(path)
  if not path or path == '' then
    return nil
  end
  if path:find('^%a[%w%-]*://') then
    return nil
  end
  return path
end

---@param start string|number|nil buffer, path, or bufnr
---@return string[]
local function dir_candidates(start)
  local seen = {}
  local out = {}
  local function add(raw)
    if not raw or raw == '' then
      return
    end
    local dir = raw
    if vim.fn.isdirectory(dir) ~= 1 then
      dir = vim.fn.fnamemodify(dir, ':p:h')
    else
      dir = vim.fn.fnamemodify(dir, ':p'):gsub('/$', '')
    end
    if dir == '' or seen[dir] then
      return
    end
    seen[dir] = true
    out[#out + 1] = dir
  end

  if type(start) == 'number' then
    add(real_file_path(vim.api.nvim_buf_get_name(start)))
  elseif type(start) == 'string' then
    add(real_file_path(start))
    if vim.fn.isdirectory(start) == 1 then
      add(start)
    end
  end

  add(vim.loop.cwd())
  return out
end

---@param start string|number|nil buffer path, directory, or nil for cwd
---@return string|nil
function M.git_toplevel(start)
  for _, dir in ipairs(dir_candidates(start)) do
    local root = git_toplevel_dir(dir)
    if root then
      return root
    end
    local fs_root = vim.fs.root(dir, { '.git' })
    if fs_root then
      root = git_toplevel_dir(fs_root)
      if root then
        return root
      end
    end
  end
  return nil
end

---@param root string
---@return table[]
function M.stacks_at(root)
  root = vim.fn.fnamemodify(root, ':p'):gsub('/$', '')
  local stacks = {}
  for _, spec in ipairs(MANIFESTS) do
    for _, name in ipairs(spec.paths) do
      local path = root .. '/' .. name
      if vim.fn.filereadable(path) == 1 then
        stacks[#stacks + 1] = {
          kind = spec.kind,
          path = path,
          mtime = vim.fn.getftime(path),
        }
        break
      end
    end
  end
  return stacks
end

local function stack_kinds(stacks)
  local kinds = {}
  for _, s in ipairs(stacks) do
    kinds[s.kind] = true
  end
  return kinds
end

local function cache_fingerprint(stacks)
  local parts = {}
  for _, s in ipairs(stacks) do
    parts[#parts + 1] = s.kind .. ':' .. tostring(s.mtime)
  end
  table.sort(parts)
  return table.concat(parts, '|')
end

local function norm_dir(path)
  path = vim.fn.fnamemodify(path, ':p'):gsub('/$', '')
  local ok, real = pcall(vim.uv.fs_realpath, path)
  if ok and real then
    return real:gsub('/$', '')
  end
  return path
end

local function under_git_root(dir, git_root)
  dir = norm_dir(dir)
  git_root = norm_dir(git_root)
  return dir == git_root or dir:find(git_root .. '/', 1, true) == 1
end

local function has_root_package(git_root)
  return vim.fn.filereadable(git_root .. '/package.json') == 1
end

local function editor_project_root(git_root)
  local marker = git_root .. '/.editor-project-root'
  if vim.fn.filereadable(marker) ~= 1 then
    return nil
  end
  local line = vim.trim(vim.fn.readfile(marker)[1] or '')
  if line == '' then
    return nil
  end
  local dir = norm_dir(git_root .. '/' .. line)
  if vim.fn.filereadable(dir .. '/package.json') == 1 then
    return dir
  end
  return nil
end

--- Walk cwd/buffer ancestors for package.json, bounded by git root.
---@param start string|number|nil
---@param git_root string
---@return string|nil
function M.nearest_node_root(start, git_root)
  git_root = norm_dir(git_root)
  if has_root_package(git_root) then
    return git_root
  end

  for _, dir in ipairs(dir_candidates(start)) do
    dir = norm_dir(dir)
    local walk = dir
    while under_git_root(walk, git_root) do
      if vim.fn.filereadable(walk .. '/package.json') == 1 then
        return walk
      end
      if walk == git_root then
        break
      end
      walk = norm_dir(vim.fn.fnamemodify(walk, ':h'))
    end
  end

  return editor_project_root(git_root)
end

local function node_stack_at(node_root)
  local path = node_root .. '/package.json'
  return {
    kind = 'node',
    path = path,
    mtime = vim.fn.getftime(path),
    project_root = node_root,
  }
end

local function merge_node_stack(stacks, node_root)
  if not node_root then
    return stacks
  end
  for _, s in ipairs(stacks) do
    if s.kind == 'node' then
      if not s.project_root then
        s.project_root = vim.fn.fnamemodify(s.path, ':h')
      end
      return stacks
    end
  end
  local copy = vim.deepcopy(stacks)
  copy[#copy + 1] = node_stack_at(node_root)
  return copy
end

--- Nearest Node package for detect/run: git root when it has package.json, else
--- buffer/cwd ancestors (within git), else `.editor-project-root` under git root.
--- Node facets should read manifests and run CLIs here, not blindly at ctx.root.
---@param ctx table facets anchor ctx
---@return string
function M.node_project_root(ctx)
  if ctx and ctx.node_root then
    return ctx.node_root
  end
  return ctx and ctx.root or vim.loop.cwd()
end

--- CLI/detect cwd for a facet from its `requires` list (node → nested package).
---@param ctx table|nil
---@param requires string[]|nil
---@return string
function M.working_root(ctx, requires)
  if not ctx then
    return vim.loop.cwd()
  end
  for _, kind in ipairs(requires or {}) do
    if kind == 'node' then
      return M.node_project_root(ctx)
    end
  end
  return ctx.root
end

--- Short label for picker rows (path under git root, or `git root`).
---@param ctx table|nil
---@param workdir string
---@return string
function M.provenance_hint(ctx, workdir)
  if not workdir or workdir == '' then
    return ''
  end
  workdir = norm_dir(workdir)
  local git = ctx and norm_dir(ctx.root) or workdir
  if workdir == git then
    return 'git root'
  end
  local prefix = git .. '/'
  if workdir:find(prefix, 1, true) == 1 then
    return workdir:sub(#prefix + 1)
  end
  return vim.fn.fnamemodify(workdir, ':t')
end

--- Picker title segment: repo name, optional nested node path, anchor source.
---@param ctx table
---@return string
function M.picker_anchor_title(ctx)
  if not ctx or not ctx.root then
    return 'no repo'
  end
  local git_label = vim.fn.fnamemodify(ctx.root, ':t')
  local from = ctx.anchor_from
  local from_tag = from == 'cwd' and 'cwd' or (from == 'last' and 'last buffer' or 'buffer')
  local node = M.node_project_root(ctx)
  if norm_dir(node) ~= norm_dir(ctx.root) then
    return ('%s · %s (%s)'):format(git_label, M.provenance_hint(ctx, node), from_tag)
  end
  return ('%s (%s)'):format(git_label, from_tag)
end

---@param start string|number|nil
---@return table|nil ctx
function M.resolve(start)
  local root = M.git_toplevel(start)
  if not root then
    return nil
  end
  root = norm_dir(root)
  local node_root = M.nearest_node_root(start, root)
  local stacks = merge_node_stack(M.stacks_at(root), node_root)
  local workspace = require('nx.workspace')
  local fp = cache_fingerprint(stacks)
  if node_root and node_root ~= root then
    fp = fp .. '|node_root:' .. node_root .. ':' .. tostring(vim.fn.getftime(node_root .. '/package.json'))
  end
  return {
    root = root,
    node_root = node_root,
    stacks = stacks,
    stack_kinds = stack_kinds(stacks),
    git_remote_id = workspace.git_remote_id(root),
    cache_key = (workspace.git_remote_id(root) or root) .. '\0' .. fp,
  }
end

return M
