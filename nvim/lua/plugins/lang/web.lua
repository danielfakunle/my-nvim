-- CSS (css, scss, less), HTML and Tailwind CSS. cssls and html come as lspconfig ships them (conform's oxfmt rule
-- formats these filetypes). Colour swatches come from 0.12's vim.lsp.document_color,
-- on by default with the background style, so there's no colorizer plugin: hex colours show only where a server
-- provides colours (cssls, tailwind). See "Language server settings per language feature".

-- lspconfig's root markers, without its `.git` fallback.
local tailwind_markers = {
  'tailwind.config.js',
  'tailwind.config.cjs',
  'tailwind.config.mjs',
  'tailwind.config.ts',
  'postcss.config.js',
  'postcss.config.cjs',
  'postcss.config.mjs',
  'postcss.config.ts',
  'theme/static_src/tailwind.config.js',
  'theme/static_src/tailwind.config.cjs',
  'theme/static_src/tailwind.config.mjs',
  'theme/static_src/tailwind.config.ts',
  'theme/static_src/postcss.config.js',
}

local monorepo_markers = { 'pnpm-workspace.yaml', 'turbo.json', 'nx.json' }

-- Whether file is a package.json with a top-level "workspaces" field.
---@param file string
local function has_workspaces(file)
  local fd = io.open(file, 'r')
  if not fd then return false end
  local text = fd:read('*a')
  fd:close()
  local ok, pkg = pcall(vim.json.decode, text)
  return ok and type(pkg) == 'table' and type(pkg.workspaces) == 'table'
end

-- The nearest JS monorepo root above dir, no higher than its git repo: a workspace marker, or a package.json with
-- a "workspaces" field. (A stray turbo.json in ~/Developer mustn't start the server for every repo below it.)
---@param dir string
---@return string?
local function monorepo_root(dir)
  local top = vim.fs.root(dir, '.git')
  for parent in vim.fs.parents(dir .. '/_') do
    for _, marker in ipairs(monorepo_markers) do
      if vim.uv.fs_stat(parent .. '/' .. marker) then return parent end
    end
    if has_workspaces(parent .. '/package.json') then return parent end
    if parent == top then return nil end
  end
end

-- Tailwind v4 needs no config file, so lspconfig falls back to `.git`, starting the server in every repo. Here the
-- fallback is a JS monorepo root instead, where the server finds every Tailwind project itself; anything else
-- (a non-JS repo, a lone package without Tailwind) never starts it.
---@param bufnr integer
---@param on_dir fun(root_dir?: string)
local function tailwind_root(bufnr, on_dir)
  local util = require('lspconfig.util')
  local fname = vim.api.nvim_buf_get_name(bufnr)
  if fname == '' then return end
  local markers = util.insert_package_json(vim.deepcopy(tailwind_markers), 'tailwindcss', fname)
  markers = util.root_markers_with_field(markers, { 'mix.lock', 'Gemfile.lock' }, 'tailwind', fname)
  local found = vim.fs.find(markers, { path = fname, upward = true })[1]
  local root = found and vim.fs.dirname(found) or monorepo_root(vim.fs.dirname(fname))
  if root then on_dir(root) end
end

---@type config.Feature
return {
  name = 'CSS, HTML and Tailwind',
  tools = {
    { 'vscode-css-language-server', brew = 'vscode-langservers-extracted', lsp = { 'cssls' } },
    { 'vscode-html-language-server', brew = 'vscode-langservers-extracted', lsp = { 'html' } },
    { 'tailwindcss-language-server', brew = 'tailwindcss-language-server', lsp = { 'tailwindcss' } },
  },
  servers = {
    cssls = {},
    html = {},
    tailwindcss = {
      root_dir = tailwind_root,
      settings = { tailwindCSS = { classFunctions = { 'cn', 'clsx', 'cva', 'tw', 'twMerge', 'cx' } } },
    },
  },
  formatters = { css = 'oxfmt_rule', scss = 'oxfmt_rule', less = 'oxfmt_rule', html = 'oxfmt_rule' },
  parsers = { 'css', 'html', 'scss' }, -- no less or tailwind parser exists
  setup = function()
    -- Markdown never holds Tailwind classes; MDX (JSX) can. lspconfig's list is only there once lspconfig is on the
    -- runtimepath, so it's read here rather than in the Declaration.
    vim.lsp.config('tailwindcss', {
      filetypes = vim.tbl_filter(function(ft) return ft ~= 'markdown' end, vim.lsp.config.tailwindcss.filetypes or {}),
    })
  end,
}
