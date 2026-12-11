local anchor = require('facets.anchor')

local M = {}

local FACET_MODULES = {
  'facets.eslint',
  'facets.tsc',
  'facets.knip',
  'facets.playwright',
  'facets.kotlin',
  'facets.python',
  'facets.go',
}

local facet_defs = {}
local active_cache = {}
M.last_ctx = nil

local function load_facets()
  if #facet_defs > 0 then
    return facet_defs
  end
  for _, mod in ipairs(FACET_MODULES) do
    local ok, def = pcall(require, mod)
    if ok and type(def) == 'table' and def.id and def.detect then
      facet_defs[#facet_defs + 1] = def
    else
      vim.notify('facets: failed to load ' .. mod, vim.log.levels.WARN)
    end
  end
  return facet_defs
end

function M.all_defs()
  return load_facets()
end

local function requires_met(def, ctx)
  if not def.requires or #def.requires == 0 then
    return true
  end
  for _, kind in ipairs(def.requires) do
    if not ctx.stack_kinds[kind] then
      return false
    end
  end
  return true
end

function M.invalidate()
  active_cache = {}
end

function M.remember_ctx(ctx)
  if ctx and ctx.root then
    M.last_ctx = ctx
  end
end

--- Resolve anchor: current buffer, cwd, then last file-backed repo (e.g. tree/picker focused).
---@param bufnr number|nil
---@return table|nil ctx
function M.resolve_smart(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  local ctx = M.resolve(bufnr)
  if ctx then
    return vim.tbl_extend('force', ctx, { anchor_from = 'buffer' })
  end
  ctx = M.resolve(vim.loop.cwd())
  if ctx then
    return vim.tbl_extend('force', ctx, { anchor_from = 'cwd' })
  end
  if M.last_ctx then
    return vim.tbl_extend('force', M.last_ctx, { anchor_from = 'last' })
  end
  return nil
end

---@param ctx table|nil from anchor.resolve
---@return table[] active facet defs with optional meta
function M.active(ctx)
  if not ctx then
    return {}
  end
  local cached = active_cache[ctx.cache_key]
  if cached then
    return cached
  end

  local out = {}
  for _, def in ipairs(load_facets()) do
    if requires_met(def, ctx) then
      local ok, detected, meta = pcall(def.detect, ctx)
      if ok and detected then
        out[#out + 1] = { def = def, meta = meta }
      end
    end
  end
  active_cache[ctx.cache_key] = out
  return out
end

---@param start string|number|nil
---@return table|nil ctx
function M.resolve(start)
  return anchor.resolve(start)
end

---@param start string|number|nil
---@return table[] active
function M.active_for(start)
  return M.active(M.resolve(start))
end

--- Active facet ids for a buffer path (convenience).
---@param bufnr number|nil
---@return string[]
function M.active_ids(bufnr)
  bufnr = bufnr or 0
  local path = vim.api.nvim_buf_get_name(bufnr)
  if path == '' then
    path = nil
  end
  local ctx = M.resolve(path or bufnr)
  local ids = {}
  for _, entry in ipairs(M.active(ctx)) do
    ids[#ids + 1] = entry.def.id
  end
  return ids
end

function M.has_facet(id, start)
  for _, entry in ipairs(M.active_for(start)) do
    if entry.def.id == id then
      return true
    end
  end
  return false
end

--- Active facets only (detect + stack passed) with a wired facet.trouble runner.
---@param ctx table|nil
---@param runners table|nil optional set of runner names, e.g. RUNNERS from facets.trouble
---@return table[]
function M.trouble_choices(ctx, runners)
  if not ctx then
    return {}
  end
  local choices = {}
  for _, entry in ipairs(M.active(ctx)) do
    local trouble = entry.def.trouble
    if trouble and trouble.label and trouble.runner then
      if not runners or runners[trouble.runner] then
        local def = entry.def
        local workdir = anchor.working_root(ctx, def.requires)
        choices[#choices + 1] = {
          facet_id = def.id,
          label = trouble.label,
          runner = trouble.runner,
          workdir = workdir,
          provenance = anchor.provenance_hint(ctx, workdir),
        }
      end
    end
  end
  table.sort(choices, function(a, b)
    return a.label < b.label
  end)
  return choices
end

return M
