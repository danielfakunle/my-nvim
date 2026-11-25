-- Startup for every test child, and the base of scripts/test_init.lua (the runner): the checkout and deps/xdg on the
-- paths, and no way out to the network or to the user's git config. Children inherit these env vars.
vim.opt.runtimepath:prepend(vim.fn.getcwd())
dofile('scripts/env.lua')

-- Tests stay offline: a proxy on a closed local port makes any curl or git download fail at once.
for _, var in ipairs({ 'http_proxy', 'https_proxy', 'HTTP_PROXY', 'HTTPS_PROXY', 'all_proxy', 'ALL_PROXY' }) do
  vim.env[var] = 'http://127.0.0.1:9'
end
vim.env.no_proxy, vim.env.NO_PROXY = nil, nil

-- Test repos commit the same on every machine: no global hooks or commit signing.
vim.env.GIT_CONFIG_GLOBAL = '/dev/null'
vim.env.GIT_CONFIG_NOSYSTEM = '1'
