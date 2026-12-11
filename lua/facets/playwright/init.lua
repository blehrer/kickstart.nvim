local anchor = require('facets.anchor')
local cli = require('facets.playwright.cli')

local M = {}

M.id = 'playwright.e2e'
M.requires = { 'node' }

local PW_CONFIG_NAMES = {
  'playwright.config.ts',
  'playwright.config.js',
  'playwright.config.mjs',
}

local function has_playwright_dep(pkg)
  if not pkg then
    return false
  end
  for _, key in ipairs({ 'dependencies', 'devDependencies' }) do
    local deps = pkg[key]
    if type(deps) == 'table' and deps['@playwright/test'] then
      return true
    end
  end
  return false
end

function M.detect(ctx)
  local proj = anchor.node_project_root(ctx)
  for _, name in ipairs(PW_CONFIG_NAMES) do
    if vim.fn.filereadable(proj .. '/' .. name) == 1 then
      return true
    end
  end
  return has_playwright_dep(anchor.read_json(proj .. '/package.json'))
end

M.pw_context_path = nil
M.active_session = nil

local function in_project(path, nx_root)
  if not nx_root or nx_root == '' then
    return true
  end
  local root = vim.fn.fnamemodify(nx_root, ':p')
  local norm = vim.fn.fnamemodify(path, ':p')
  return norm:find(root, 1, true) ~= nil
end

local E2E_ENV_CACHE = vim.fn.stdpath('data') .. '/neotest-pw-e2e-env.json'
local e2e_config_by_pw_dir = anchor.read_json(E2E_ENV_CACHE) or {}

local function save_e2e_cache()
  vim.fn.writefile({ vim.fn.json_encode(e2e_config_by_pw_dir) }, E2E_ENV_CACHE)
end

--- Directory containing a Playwright config, or nil (no git/cwd fallback).
function M.find_pw_config_dir(start_path)
  local dir = vim.fn.fnamemodify(start_path or vim.loop.cwd(), ':p'):gsub('/$', '')
  if vim.fn.isdirectory(dir) ~= 1 then
    dir = vim.fn.fnamemodify(dir, ':h')
  end
  while dir ~= '/' and dir ~= '' do
    for _, name in ipairs(PW_CONFIG_NAMES) do
      if vim.fn.filereadable(dir .. '/' .. name) == 1 then
        return dir
      end
    end
    local parent = vim.fn.fnamemodify(dir, ':h')
    if parent == dir then
      break
    end
    dir = parent
  end
  return nil
end

function M.find_pw_dir(start_path)
  return M.find_pw_config_dir(start_path) or anchor.git_toplevel(start_path) or vim.loop.cwd()
end

function M.resolve_anchor_path()
  if M.pw_context_path and M.pw_context_path ~= '' then
    return M.pw_context_path
  end
  local buf = vim.api.nvim_buf_get_name(0)
  if buf ~= '' and not vim.bo.filetype:match('^neotest') then
    return buf
  end
  return vim.loop.cwd()
end

function M.is_pw_spec(path)
  if not path:match('%.[tj]sx?$') then
    return false
  end
  if not (path:match('%.spec%.[tj]sx?$') or path:match('%.test%.[tj]sx?$')) then
    return false
  end
  return path:find('-e2e', 1, true) ~= nil or path:find('/e2e/', 1, true) ~= nil
end

function M.spec_files(root_dir)
  if not root_dir or vim.fn.isdirectory(root_dir) ~= 1 then
    return {}
  end
  local specs = {}
  local seen = {}
  for _, pat in ipairs({ '**/*.spec.ts', '**/*.spec.tsx', '**/*.test.ts', '**/*.test.tsx' }) do
    for _, path in ipairs(vim.fn.globpath(root_dir, pat, false, true)) do
      if not seen[path] and M.is_pw_spec(path) then
        seen[path] = true
        specs[#specs + 1] = path
      end
    end
  end
  table.sort(specs)
  return specs
end

function M.e2e_configurations(pw_dir)
  local data = anchor.read_json(pw_dir .. '/project.json')
  local configs = data and vim.tbl_get(data, 'targets', 'e2e', 'configurations')
  if type(configs) == 'table' then
    local names = vim.tbl_keys(configs)
    table.sort(names)
    return names
  end
  local names = {}
  for _, file in ipairs(vim.fn.globpath(pw_dir, '.env.*', true, true)) do
    local name = vim.fn.fnamemodify(file, ':t'):match('^%.env%.(.+)$')
    if name and name ~= 'example' and name ~= 'local' then
      names[#names + 1] = name
    end
  end
  table.sort(names)
  return names
end

function M.parse_dotenv(path)
  local result = {}
  if vim.fn.filereadable(path) ~= 1 then
    return result
  end
  for line in io.lines(path) do
    line = line:match('^%s*(.-)%s*$')
    if line ~= '' and not line:match('^#') then
      local key, val = line:match('^([%w_]+)%s*=%s*(.*)$')
      if key and val then
        val = val:match('^"(.*)"$') or val:match("^'(.*)'$") or val
        result[key] = val
      end
    end
  end
  return result
end

function M.apply_env(pw_dir, config_name)
  local merged = vim.tbl_extend('force', M.parse_dotenv(pw_dir .. '/.env'), M.parse_dotenv(pw_dir .. '/.env.' .. config_name))
  require('neotest-playwright.adapter-options').options.env = merged
  e2e_config_by_pw_dir[pw_dir] = config_name
  save_e2e_cache()
  return merged
end

function M.ensure_env(pw_dir)
  local name = e2e_config_by_pw_dir[pw_dir]
  if name then
    M.apply_env(pw_dir, name)
  end
end

function M.saved_e2e_config(pw_dir)
  return e2e_config_by_pw_dir[pw_dir]
end

function M.pick_flags()
  cli.pick_flags(function(args)
    require('neotest-playwright.adapter-options').options.extra_args = args or {}
    local msg = #args > 0 and table.concat(args, ' ') or 'none'
    vim.notify('Playwright flags: ' .. msg, vim.log.levels.INFO)
  end)
end

function M.pick_project()
  local options = require('neotest-playwright.adapter-options').options
  local persist = require('neotest-playwright.persist')
  local report = require('neotest-playwright.playwright').get_config()
  local projects = vim.tbl_get(report, 'config', 'projects') or {}
  local choices = { '(all projects)' }
  for _, p in ipairs(projects) do
    if p and p.name then
      choices[#choices + 1] = p.name
    end
  end

  local current = options.projects and options.projects[1] or '(all projects)'
  Snacks.picker.select(choices, {
    prompt = ('Playwright project (current: %s):'):format(current),
  }, function(choice)
    if not choice then
      return
    end
    local selected = choice == '(all projects)' and {} or { choice }
    options.projects = selected
    if options.persist_project_selection then
      persist.saveProjectCache({ projects = selected })
    end
    vim.cmd('NeotestPlaywrightRefresh')
    vim.notify('Playwright project → ' .. choice, vim.log.levels.INFO)
  end)
end

local function has_workers_flag(parts)
  for _, part in ipairs(parts) do
    if part:match('^%-%-workers=') or part == '--workers' then
      return true
    end
  end
  return false
end

local function has_reporter_flag(parts)
  for _, part in ipairs(parts) do
    if part:match('^%-%-reporter=') or part == '--reporter' then
      return true
    end
  end
  return false
end

-- ponytail: no --debug — Inspector ignores IDE breakpoints; force list reporter so dist/ writes cannot kill the run
local function dap_playwright_args(cmd)
  local args = {}
  local saw_test = false
  for i = 2, #cmd do
    local part = cmd[i]
    if part == 'test' then
      args[#args + 1] = 'test'
      saw_test = true
    elseif part ~= '--debug' and not part:match('^%-%-reporter=') then
      args[#args + 1] = part
    end
  end
  if not saw_test then
    table.insert(args, 1, 'test')
  end
  if not has_workers_flag(args) then
    args[#args + 1] = '--workers=1'
  end
  if not has_reporter_flag(args) then
    args[#args + 1] = '--reporter=list'
  end
  return args
end

M.dap_log_path = vim.fn.stdpath('data') .. '/dap-last.log'

local function log_dap(line)
  local path = M.dap_log_path
  local prior = vim.fn.filereadable(path) == 1 and table.concat(vim.fn.readfile(path), '\n') .. '\n' or ''
  vim.fn.writefile({ prior .. line }, path)
end

function M.launch_dap(cfg)
  local args = cfg.runtimeArgs or {}
  local cmd_line = table.concat(vim.list_extend({ cfg.runtimeExecutable or '?' }, args), ' ')
  local msg = ('DAP → %s (cwd %s)'):format(cmd_line, cfg.cwd or '?')
  vim.notify(msg, vim.log.levels.INFO)
  log_dap(('%s %s'):format(os.date('!%Y-%m-%dT%H:%M:%SZ'), msg))

  require('dap').run(vim.tbl_extend('force', cfg, {
    type = 'pwa-node',
    request = 'launch',
    sourceMaps = true,
    outputCapture = 'std',
    resolveSourceMapLocations = { '${workspaceFolder}/**', '!**/node_modules/**' },
  }))
end

function M.nx_session_env(session)
  local env = vim.tbl_extend('force', vim.fn.environ(), require('neotest-playwright.adapter-options').options.env or {})
  if session.nx_project then
    env.NX_TASK_TARGET_PROJECT = session.nx_project
  end
  if session.env and session.env ~= '' then
    env.NX_TASK_TARGET_CONFIGURATION = session.env
  end
  return env
end

function M.run_nx_dap(session)
  local ws = session.workspace_root
  local pw_dir = session.nx_root
  if not ws or not pw_dir then
    vim.notify('Playwright DAP: missing workspace_root or nx_root', vim.log.levels.ERROR)
    return
  end

  local bin = ws .. '/node_modules/.bin/playwright'
  if vim.fn.executable(bin) ~= 1 then
    vim.notify('playwright not found: ' .. bin, vim.log.levels.ERROR)
    return
  end

  M.apply_session(session)
  local extra = vim.tbl_filter(function(part)
    return part ~= '--debug'
  end, session:extra_parts())

  local build_command = require('neotest-playwright.build-command').buildCommand
  local cmd = build_command({
    bin = bin,
    config = pw_dir .. '/playwright.config.ts',
    projects = session.pw_project and { session.pw_project } or {},
  }, extra)

  M.launch_dap({
    name = ('Nx %s:%s'):format(session.nx_project, session.env or 'default'),
    runtimeExecutable = bin,
    runtimeArgs = dap_playwright_args(cmd),
    cwd = pw_dir,
    env = M.nx_session_env(session),
  })
end

local function dap_strategy(spec, label)
  local bin = spec.command[1]
  return {
    name = label,
    runtimeExecutable = bin,
    runtimeArgs = dap_playwright_args(spec.command),
    cwd = spec.cwd,
    env = spec.env,
  }
end

local function attach_dap_strategy(spec, label)
  local base = {
    type = 'pwa-node',
    request = 'launch',
    sourceMaps = true,
    outputCapture = 'std',
    resolveSourceMapLocations = { '${workspaceFolder}/**', '!**/node_modules/**' },
  }
  if spec[1] then
    for _, item in ipairs(spec) do
      item.strategy = vim.tbl_extend('force', base, dap_strategy(item, label))
    end
    return spec
  end
  spec.strategy = vim.tbl_extend('force', base, dap_strategy(spec, label))
  return spec
end

local DISCOVER_QUERY = [[
  ; -- Namespaces --
  (call_expression
    function: (member_expression) @func_name (#eq? @func_name "test.describe")
    arguments: (arguments . (string (string_fragment) @namespace.name))) @namespace.definition

  ; -- Tests --
  (call_expression
    function: (identifier) @func_name (#eq? @func_name "test")
    arguments: (arguments . (string (string_fragment) @test.name))) @test.definition

  (call_expression
    function: (member_expression) @func_name (#any-of? @func_name "test.only" "test.fixme" "test.skip")
    arguments: (arguments . (string (string_fragment) @test.name))) @test.definition
]]

function M.wrap_adapter(adapter)
  -- ponytail: upstream neotest-playwright captures (arguments) as @test.definition (fails when `(` is on the line
  -- before the title) and omits `.` anchor (matches `{ tag: [...] }` strings as test names).
  adapter.discover_positions = function(path)
    local lib = require('neotest.lib')
    local discover = require('neotest-playwright.discover')
    local options = require('neotest-playwright.adapter-options').options
    if lib.subprocess.enabled() then
      lib.subprocess.call("require('neotest-playwright.discover').populate_data")
    else
      discover.populate_data()
    end
    return lib.treesitter.parse_positions(path, DISCOVER_QUERY, {
      nested_tests = true,
      position_id = 'require("neotest-playwright.discover")._position_id',
      build_position = options.enable_dynamic_test_discovery
          and 'require("neotest-playwright.discover")._build_position'
        or nil,
    })
  end

  local orig = adapter.build_spec
  adapter.build_spec = function(args)
    local pos = args.tree:data()
    local session = M.active_session
    if session and session.nx_root and in_project(pos.path, session.nx_root) then
      M.pw_context_path = session.nx_root
      if session.env then
        M.apply_env(session.nx_root, session.env)
      else
        M.ensure_env(session.nx_root)
      end
      local opts = require('neotest-playwright.adapter-options').options
      opts.extra_args = session:extra_parts()
      opts.projects = session.pw_project and { session.pw_project } or {}
    else
      M.pw_context_path = pos.path
      M.ensure_env(M.find_pw_dir(pos.path))
    end
    local spec = orig(args)
    if spec and args.strategy == 'dap' then
      local label = 'Playwright: ' .. vim.fn.fnamemodify(pos.path, ':t')
      attach_dap_strategy(spec, label)
    end
    return spec
  end
  return adapter
end

function M.adapter_options()
  return {
    persist_project_selection = true,
    enable_dynamic_test_discovery = true,
    experimental = { telescope = { enabled = false } },
    get_playwright_binary = function()
      local start = M.resolve_anchor_path()
      local root = anchor.git_toplevel(start) or M.find_pw_dir(start)
      return root .. '/node_modules/.bin/playwright'
    end,
    get_playwright_config = function()
      return M.find_pw_dir(M.resolve_anchor_path()) .. '/playwright.config.ts'
    end,
    get_cwd = function()
      return M.find_pw_dir(M.resolve_anchor_path())
    end,
    filter_dir = function(name)
      local skip = { node_modules = true, dist = true, ['.nx'] = true, ['.git'] = true, coverage = true }
      return not skip[name]
    end,
    is_test_file = M.is_pw_spec,
  }
end

--- Sync wizard session into neotest-playwright adapter options.
function M.apply_session(session)
  M.active_session = session
  if session.nx_root then
    M.pw_context_path = session.nx_root
  end
  if session.nx_root and session.env then
    M.apply_env(session.nx_root, session.env)
  elseif session.nx_root then
    M.ensure_env(session.nx_root)
  end
  local opts = require('neotest-playwright.adapter-options').options
  opts.extra_args = session:extra_parts()
  opts.projects = session.pw_project and { session.pw_project } or {}
end

function M.clear_session()
  M.active_session = nil
end

function M.pick_e2e_env()
  local pw_dir = M.find_pw_dir(M.resolve_anchor_path())
  local configs = M.e2e_configurations(pw_dir)
  if #configs == 0 then
    vim.notify('No e2e configurations or .env.* files in ' .. pw_dir, vim.log.levels.WARN)
    return
  end

  local current = e2e_config_by_pw_dir[pw_dir]
  local prompt = current and ('e2e env (current: ' .. current .. '):') or 'e2e env:'
  Snacks.picker.select(configs, { prompt = prompt }, function(choice)
    if not choice then
      return
    end
    local merged = M.apply_env(pw_dir, choice)
    local url = merged.BASE_URL or '(no BASE_URL in .env)'
    vim.notify('e2e → ' .. choice .. '  ' .. url, vim.log.levels.INFO)
  end)
end

function M.run_dap(opts)
  opts = opts or {}
  local buf_path = opts.path or vim.api.nvim_buf_get_name(0)
  if not M.is_pw_spec(buf_path) then
    require('neotest').run.run({ strategy = 'dap' })
    return
  end

  local pw_dir = M.find_pw_dir(buf_path)
  local adapter_opts = require('neotest-playwright.adapter-options').options
  local build_command = require('neotest-playwright.build-command').buildCommand
  local session = opts.session or M.active_session
  local env = session and M.nx_session_env(session) or vim.tbl_extend('force', vim.fn.environ(), adapter_opts.env or {})

  local bin = adapter_opts.get_playwright_binary()
  if vim.fn.executable(bin) ~= 1 then
    vim.notify('playwright not found: ' .. bin, vim.log.levels.ERROR)
    return
  end

  local cmd = build_command({
    bin = bin,
    config = adapter_opts.get_playwright_config(),
    projects = adapter_opts.projects,
    testFilter = buf_path,
  }, adapter_opts.extra_args)

  M.launch_dap({
    name = 'Playwright: ' .. vim.fn.fnamemodify(buf_path, ':t'),
    runtimeExecutable = bin,
    runtimeArgs = dap_playwright_args(cmd),
    cwd = pw_dir,
    env = env,
  })
end

return M
