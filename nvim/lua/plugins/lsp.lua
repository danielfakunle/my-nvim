-- LSP core: nvim-lspconfig as server definitions only (its lsp/<server>.lua on 'runtimepath'), the buffer-local
-- LSP keymaps from "Keymap port from LazyVim", inlay hints and the diagnostics config. No server is enabled here:
-- each Language feature declares its own.

local function setup()
  local Snacks = require('snacks')
  local picker = Snacks.picker

  -- Snacks.rename sends willRenameFiles/didRenameFiles (mini.files renames and moves, <leader>cR), so say we support
  -- them.
  vim.lsp.config('*', {
    capabilities = { workspace = { fileOperations = { didRename = true, willRename = true } } },
  })

  -- 0.12's global gr*/gO maps give way to the buffer-local ones below. Insert/select <C-s> (signature help) is
  -- already the core Save File map.
  for _, m in ipairs({
    { 'n', 'grn' },
    { { 'n', 'x' }, 'gra' },
    { 'n', 'grr' },
    { 'n', 'gri' },
    { 'n', 'grt' },
    { 'n', 'grx' },
    { 'n', 'gO' },
  }) do
    pcall(vim.keymap.del, m[1], m[2])
  end

  -- Diagnostics, as in LazyVim. The sign glyphs are LazyVim's Nerd Font icons (escaped, so they survive editing).
  local severity = vim.diagnostic.severity
  vim.diagnostic.config({
    virtual_text = { spacing = 4, source = 'if_many', prefix = '●' },
    severity_sort = true,
    float = { source = 'if_many' },
    signs = {
      text = {
        [severity.ERROR] = '\u{f057} ',
        [severity.WARN] = '\u{f071} ',
        [severity.HINT] = '\u{f0eb} ',
        [severity.INFO] = '\u{f05a} ',
      },
    },
  })

  ---@param kind string A code action kind, applied straight away when it's the only action.
  local function code_action(kind)
    return function() vim.lsp.buf.code_action({ apply = true, context = { only = { kind }, diagnostics = {} } }) end
  end

  -- Whether a client on buf offers organize-imports code actions (statically or by registration). Through
  -- _provider_foreach, which reads both: 0.12 keys registrations by provider, so dynamic_capabilities:get() by
  -- method finds none. It's private, so if it's gone or throws, fall back to the static capability alone.
  ---@param buf integer
  local function has_organize_imports(buf)
    local found = false
    ---@param cap boolean | lsp.CodeActionOptions
    local function note_organize_imports(cap)
      for _, kind in ipairs(type(cap) == 'table' and cap.codeActionKinds or {}) do
        if kind:find('^source%.organizeImports') then found = true end
      end
    end
    for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
      if not pcall(client._provider_foreach, client, 'textDocument/codeAction', note_organize_imports) then
        note_organize_imports((client.server_capabilities or {}).codeActionProvider)
      end
    end
    return found
  end

  -- 0.12 deprecates codelens.refresh(): enabling shows the lenses and keeps them refreshed.
  local function show_codelens() vim.lsp.codelens.enable(true, { bufnr = 0 }) end

  -- Buffer-local LSP keymaps. Snacks.keymap sets each one in a buffer once an attached client supports a method in
  -- `has` (any client for keys without one), including methods the server registers after attaching.
  -- stylua: ignore
  local keys = {
    { 'gd', function() picker.lsp_definitions() end, desc = 'Goto Definition', has = 'textDocument/definition' },
    { 'gr', function() picker.lsp_references() end, desc = 'References', has = 'textDocument/references', nowait = true },
    { 'gI', function() picker.lsp_implementations() end, desc = 'Goto Implementation', has = 'textDocument/implementation' },
    { 'gy', function() picker.lsp_type_definitions() end, desc = 'Goto T[y]pe Definition', has = 'textDocument/typeDefinition' },
    { 'gD', vim.lsp.buf.declaration, desc = 'Goto Declaration', has = 'textDocument/declaration' },
    { 'gai', function() picker.lsp_incoming_calls() end, desc = 'C[a]lls Incoming', has = 'callHierarchy/incomingCalls' },
    { 'gao', function() picker.lsp_outgoing_calls() end, desc = 'C[a]lls Outgoing', has = 'callHierarchy/outgoingCalls' },
    { 'K', function() vim.lsp.buf.hover() end, desc = 'Hover', has = 'textDocument/hover' },
    { 'gK', function() vim.lsp.buf.signature_help() end, desc = 'Signature Help', has = 'textDocument/signatureHelp' },
    { '<C-k>', function() vim.lsp.buf.signature_help() end, mode = 'i', desc = 'Signature Help', has = 'textDocument/signatureHelp' },
    { '<leader>ca', vim.lsp.buf.code_action, mode = { 'n', 'x' }, desc = 'Code Action', has = 'textDocument/codeAction' },
    { '<leader>cc', vim.lsp.codelens.run, mode = { 'n', 'x' }, desc = 'Run Codelens', has = 'textDocument/codeLens' },
    { '<leader>cC', show_codelens, desc = 'Refresh & Display Codelens', has = 'textDocument/codeLens' },
    { '<leader>cr', vim.lsp.buf.rename, desc = 'Rename', has = 'textDocument/rename' },
    { '<leader>cA', code_action('source'), desc = 'Source Action', has = 'textDocument/codeAction' },
    { '<leader>co', code_action('source.organizeImports'), desc = 'Organize Imports', has = 'textDocument/codeAction', enabled = has_organize_imports },
    { '<leader>cR', function() Snacks.rename.rename_file() end, desc = 'Rename File', has = { 'workspace/willRenameFiles', 'workspace/didRenameFiles' } },
    { '<leader>cl', function() picker.lsp_config() end, desc = 'Lsp Info' },
    { '<leader>ss', function() picker.lsp_symbols() end, desc = 'LSP Symbols', has = 'textDocument/documentSymbol' },
    { '<leader>sS', function() picker.lsp_workspace_symbols() end, desc = 'LSP Workspace Symbols', has = 'workspace/symbol' },
    -- Snacks words: references to the word under the cursor. Buffer-local, so they win over ftplugins' ]] and [[
    -- (python, markdown, ...), which stay where no server highlights references.
    { ']]', function() Snacks.words.jump(vim.v.count1) end, desc = 'Next Reference', has = 'textDocument/documentHighlight' },
    { '[[', function() Snacks.words.jump(-vim.v.count1) end, desc = 'Prev Reference', has = 'textDocument/documentHighlight' },
    { '<a-n>', function() Snacks.words.jump(vim.v.count1, true) end, desc = 'Next Reference', has = 'textDocument/documentHighlight' },
    { '<a-p>', function() Snacks.words.jump(-vim.v.count1, true) end, desc = 'Prev Reference', has = 'textDocument/documentHighlight' },
  }

  for _, key in ipairs(keys) do
    local has = key.has
    local methods = type(has) == 'table' and has or { has or false }
    for _, method in ipairs(methods) do
      local filter = { method = method or nil } ---@type vim.lsp.get_clients.Filter
      Snacks.keymap.set(key.mode or 'n', key[1], key[2], {
        desc = key.desc,
        nowait = key.nowait,
        enabled = key.enabled,
        lsp = filter,
      })
    end
  end

  -- Inlay hints on in file buffers whose server offers them. <leader>uh toggles them.
  Snacks.util.lsp.on({ method = 'textDocument/inlayHint' }, function(buf)
    if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buftype == '' then
      vim.lsp.inlay_hint.enable(true, { bufnr = buf })
    end
  end)
end

---@type config.Feature
return {
  -- Shared with core keymaps (<leader>cd) and formatting (<leader>cf, cF); most code keys are the LSP's.
  clues = { ['<Leader>c'] = 'code' },
  setup = setup,
}
