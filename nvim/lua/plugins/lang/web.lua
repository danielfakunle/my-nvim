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

-- Tailwind v4 needs no config file, so lspconfig falls back to `.git`, starting the server in every repo. Here the
-- fallback is Project detection's JS monorepo root instead, where the server finds every Tailwind project itself;
-- anything else (a non-JS repo, a lone package without Tailwind) never starts it.
---@param bufnr integer
---@param on_dir fun(root_dir?: string)
local function tailwind_root(bufnr, on_dir)
  local util, project = require('lspconfig.util'), require('util.project')
  local fname = vim.api.nvim_buf_get_name(bufnr)
  if fname == '' then return end
  local markers = util.insert_package_json(vim.deepcopy(tailwind_markers), 'tailwindcss', fname)
  markers = util.root_markers_with_field(markers, { 'mix.lock', 'Gemfile.lock' }, 'tailwind', fname)
  local root = project.nearest_config(bufnr, { markers }, '/') or project.monorepo_root(bufnr)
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
