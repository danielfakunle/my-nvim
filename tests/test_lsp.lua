local expect = MiniTest.expect
local child = require('tests.helpers').new_config_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

local function desc(mode, lhs)
  return child.lua('local lhs, mode = ...; return vim.fn.maparg(lhs, mode, false, true).desc', { lhs, mode })
end

-- Whether lhs is mapped buffer-locally in the current buffer.
local function buffer_map(mode, lhs)
  return child.lua('local lhs, mode = ...; return vim.fn.maparg(lhs, mode, false, true).buffer == 1', { lhs, mode })
end

-- Edit a real file (so 'buftype' is empty) with a filetype no server is enabled for.
local function edit_file() child.cmd('edit ' .. vim.fn.fnameescape(vim.fn.tempname() .. '.txt')) end

-- Attach an in-process fake language server with the given capabilities to the current buffer, then wait for
-- the buffer-local LSP keymaps (Snacks.keymap sets them on a short debounce).
local function attach_lsp(capabilities)
  child.lua(
    [[
    local capabilities = ...
    _G.requests = {}
    local function server(dispatchers)
      _G.dispatchers = dispatchers
      local closing = false
      return {
        request = function(method, _, callback)
          table.insert(_G.requests, method)
          callback(nil, method == 'initialize' and { capabilities = capabilities } or vim.NIL)
          return true, #_G.requests
        end,
        notify = function(method)
          if method == 'exit' then dispatchers.on_exit(0, 15) end
          return true
        end,
        is_closing = function() return closing end,
        terminate = function() closing = true end,
      }
    end
    vim.lsp.start({ name = 'fake', cmd = server, root_dir = vim.fn.getcwd() })
    assert(vim.wait(1000, function() return #vim.lsp.get_clients({ bufnr = 0 }) > 0 end), 'fake server never attached')
    assert(vim.wait(1000, function() return vim.fn.maparg('<Space>cl', 'n') ~= '' end), 'LSP keymaps never set')
  ]],
    { capabilities }
  )
end

-- Every capability the LSP keymaps are gated on.
local all_capabilities = {
  definitionProvider = true,
  referencesProvider = true,
  implementationProvider = true,
  typeDefinitionProvider = true,
  declarationProvider = true,
  callHierarchyProvider = true,
  hoverProvider = true,
  signatureHelpProvider = {},
  codeActionProvider = { codeActionKinds = { 'quickfix', 'source.organizeImports' } },
  codeLensProvider = {},
  renameProvider = true,
  documentSymbolProvider = true,
  workspaceSymbolProvider = true,
  documentHighlightProvider = true,
  workspace = { fileOperations = { willRename = { filters = { { pattern = { glob = '**' } } } } } },
}

describe('lsp', function()
  -- Language features enable their own servers (tests/test_lang_*.lua); a definition alone enables nothing.
  it('has nvim-lspconfig server definitions without enabling them', function()
    expect.equality(child.lua_get('vim.lsp.config.gopls.cmd'), { 'gopls' })
    expect.equality(child.lua_get('vim.lsp.config.tsc ~= nil'), true)
    expect.equality(child.lua_get('vim.lsp.is_enabled("gopls")'), false)
  end)

  it(
    'tells every server the client sends file renames',
    function()
      expect.equality(child.lua_get('vim.lsp.config["*"].capabilities.workspace.fileOperations'), {
        didRename = true,
        willRename = true,
      })
    end
  )

  it("removes 0.12's global LSP keymaps", function()
    for _, m in ipairs({
      { 'n', 'grn' },
      { 'n', 'gra' },
      { 'x', 'gra' },
      { 'n', 'grr' },
      { 'n', 'gri' },
      { 'n', 'grt' },
      { 'n', 'grx' },
      { 'n', 'gO' },
    }) do
      expect.equality({ m[1], m[2], child.fn.maparg(m[2], m[1]) }, { m[1], m[2], '' })
    end
    -- Insert/select <C-s> is the core Save File map instead of signature help.
    expect.equality(desc('i', '<C-S>'), 'Save File')
    expect.equality(desc('s', '<C-S>'), 'Save File')
  end)

  it('configures diagnostics', function()
    local config = child.lua([[
      local c = vim.diagnostic.config()
      return {
        underline = c.underline,
        update_in_insert = c.update_in_insert,
        severity_sort = c.severity_sort,
        virtual_text = c.virtual_text,
        float_source = c.float.source,
        signs = c.signs.text,
      }
    ]])
    expect.equality(config, {
      underline = true,
      update_in_insert = false,
      severity_sort = true,
      virtual_text = { spacing = 4, source = 'if_many', prefix = '●' },
      float_source = 'if_many',
      signs = { '\u{f057} ', '\u{f071} ', '\u{f05a} ', '\u{f0eb} ' },
    })
  end)

  it('maps the LSP keys buffer-locally when the server supports them', function()
    edit_file()
    attach_lsp(all_capabilities)
    local expected = {
      { 'n', 'gd', 'Goto Definition' },
      { 'n', 'gr', 'References' },
      { 'n', 'gI', 'Goto Implementation' },
      { 'n', 'gy', 'Goto T[y]pe Definition' },
      { 'n', 'gD', 'Goto Declaration' },
      { 'n', 'gai', 'C[a]lls Incoming' },
      { 'n', 'gao', 'C[a]lls Outgoing' },
      { 'n', 'K', 'Hover' },
      { 'n', 'gK', 'Signature Help' },
      { 'i', '<C-K>', 'Signature Help' },
      { 'n', '<Space>ca', 'Code Action' },
      { 'x', '<Space>ca', 'Code Action' },
      { 'n', '<Space>cc', 'Run Codelens' },
      { 'x', '<Space>cc', 'Run Codelens' },
      { 'n', '<Space>cC', 'Refresh & Display Codelens' },
      { 'n', '<Space>cr', 'Rename' },
      { 'n', '<Space>cA', 'Source Action' },
      { 'n', '<Space>co', 'Organize Imports' },
      { 'n', '<Space>cR', 'Rename File' },
      { 'n', '<Space>cl', 'Lsp Info' },
      { 'n', '<Space>ss', 'LSP Symbols' },
      { 'n', '<Space>sS', 'LSP Workspace Symbols' },
      { 'n', ']]', 'Next Reference' },
      { 'n', '[[', 'Prev Reference' },
      { 'n', '<M-n>', 'Next Reference' },
      { 'n', '<M-p>', 'Prev Reference' },
    }
    for _, m in ipairs(expected) do
      expect.equality({ m[1], m[2], desc(m[1], m[2]), buffer_map(m[1], m[2]) }, { m[1], m[2], m[3], true })
    end
    expect.equality(child.cmd_capture('messages'), '')
  end)

  it('skips keys the server does not support', function()
    edit_file()
    attach_lsp({ hoverProvider = true, codeActionProvider = { codeActionKinds = { 'quickfix' } } })
    expect.equality(desc('n', 'K'), 'Hover')
    expect.equality(desc('n', '<Space>ca'), 'Code Action')
    for _, lhs in ipairs({
      'gd',
      'gr',
      'gI',
      'gy',
      'gD',
      'gK',
      '<Space>cr',
      '<Space>co',
      '<Space>cR',
      '<Space>ss',
      ']]',
    }) do
      expect.equality({ lhs, buffer_map('n', lhs) }, { lhs, false })
    end
  end)

  it('maps keys for capabilities the server registers later', function()
    edit_file()
    attach_lsp({})
    expect.equality(buffer_map('n', '<Space>cr'), false)
    child.lua([[
      _G.dispatchers.server_request('client/registerCapability', {
        registrations = { { id = 'rename', method = 'textDocument/rename' } },
      })
      vim.wait(1000, function() return vim.fn.maparg('<Space>cr', 'n') ~= '' end)
    ]])
    expect.equality(buffer_map('n', '<Space>cr'), true)
  end)

  it('maps Organize Imports once the server registers code actions of that kind', function()
    edit_file()
    attach_lsp({})
    expect.equality(buffer_map('n', '<Space>co'), false)
    child.lua([[
      _G.dispatchers.server_request('client/registerCapability', {
        registrations = {
          {
            id = 'actions',
            method = 'textDocument/codeAction',
            registerOptions = { codeActionKinds = { 'source.organizeImports.ruff' } },
          },
        },
      })
      vim.wait(1000, function() return vim.fn.maparg('<Space>co', 'n') ~= '' end)
    ]])
    expect.equality(buffer_map('n', '<Space>co'), true)
  end)

  -- _provider_foreach is private to 0.12's client: if it goes or throws, the static codeActionKinds still map the key.
  it('maps Organize Imports from the static capability when the private client API breaks', function()
    edit_file()
    child.lua("require('vim.lsp.client')._provider_foreach = function() error('gone') end")
    attach_lsp(all_capabilities)
    expect.equality(buffer_map('n', '<Space>co'), true)
    expect.equality(child.cmd_capture('messages'), '')
  end)

  it('asks for source actions and organize imports with <leader>cA and <leader>co', function()
    edit_file()
    attach_lsp(all_capabilities)
    child.lua('_G.actions = {}; vim.lsp.buf.code_action = function(opts) table.insert(_G.actions, opts) end')
    child.type_keys(' cA', ' co')
    local only = { 'source', 'source.organizeImports' }
    for i, opts in ipairs(child.lua_get('_G.actions')) do
      expect.equality(opts, { apply = true, context = { only = { only[i] }, diagnostics = {} } })
    end
    expect.equality(#child.lua_get('_G.actions'), 2)
  end)

  it("jumps to references in a filetype whose ftplugin maps ]] (python's)", function()
    child.cmd('edit ' .. vim.fn.fnameescape(vim.fn.tempname() .. '.py'))
    expect.equality(child.bo.filetype, 'python')
    attach_lsp({ documentHighlightProvider = true })
    child.lua('vim.wait(1000, function() return vim.fn.maparg("]]", "n", false, true).desc == "Next Reference" end)')
    expect.equality(desc('n', ']]'), 'Next Reference')
    child.lua('_G.jumps = {}; require("snacks").words.jump = function(...) table.insert(_G.jumps, { ... }) end')
    child.type_keys(']]', '2[[', '<M-n>', '<M-p>')
    expect.equality(child.lua_get('_G.jumps'), { { 1 }, { -2 }, { 1, true }, { -1, true } })
  end)

  it('turns on inlay hints for servers that offer them', function()
    edit_file()
    attach_lsp({ inlayHintProvider = true })
    child.lua('vim.wait(1000, function() return vim.lsp.inlay_hint.is_enabled({ bufnr = 0 }) end)')
    expect.equality(child.lua_get('vim.lsp.inlay_hint.is_enabled({ bufnr = 0 })'), true)
  end)

  it('leaves inlay hints off for servers without them', function()
    edit_file()
    attach_lsp({ hoverProvider = true })
    expect.equality(child.lua_get('vim.lsp.inlay_hint.is_enabled({ bufnr = 0 })'), false)
  end)
end)
