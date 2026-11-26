-- CSS (css, scss, less), HTML and Tailwind CSS. cssls and html come as lspconfig ships them (conform's oxfmt rule
-- formats these filetypes). Colour swatches come from 0.12's vim.lsp.document_color,
-- on by default with the background style, so there's no colorizer plugin: hex colours show only where a server
-- provides colours (cssls, tailwind). See "Language server settings per language feature".

-- Tailwind v4 needs no config file, so lspconfig falls back to `.git`, starting the server in every repo. Here the
-- server roots at Project detection's Tailwind root (lspconfig's markers, without that fallback), else at its JS
-- monorepo root, where the server finds every Tailwind project itself; anything else (a non-JS repo, a lone package
-- without Tailwind) never starts it.
---@param bufnr integer
---@param on_dir fun(root_dir?: string)
local function tailwind_root(bufnr, on_dir)
  local project = require('util.project')
  local root = project.tailwind_root(bufnr) or project.monorepo_root(bufnr)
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
