local expect = MiniTest.expect
local helpers = require('tests.helpers')
local child = helpers.new_config_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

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

-- Edit a .txt file (no server is enabled for it) committed in a temp git repo, then wait for gitsigns to attach and
-- for an in-process fake language server with every capability to attach, so every buffer-local keymap is set.
local function edit_git_buffer_with_lsp()
  local dir = child.fn.resolve(child.fn.tempname())
  child.fn.mkdir(dir, 'p')
  child.fn.writefile({ 'a' }, dir .. '/file.txt')
  for _, args in ipairs({ { 'init', '-q' }, { 'add', 'file.txt' }, { 'commit', '-qm', 'init' } }) do
    child.fn.system(vim.list_extend({ 'git', '-C', dir, '-c', 'user.name=t', '-c', 'user.email=t@t' }, args))
    expect.equality({ args[1], child.v.shell_error }, { args[1], 0 })
  end
  child.cmd('edit ' .. vim.fn.fnameescape(dir .. '/file.txt'))
  child.lua(
    [[
    local capabilities = ...
    assert(vim.wait(5000, function() return vim.b.gitsigns_status_dict ~= nil end), 'gitsigns never attached')
    local function server(dispatchers)
      local closing = false
      return {
        request = function(method, _, callback)
          callback(nil, method == 'initialize' and { capabilities = capabilities } or vim.NIL)
          return true, 1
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
    { all_capabilities }
  )
end

describe('icons', function()
  it('sets up mini.icons', function() expect.equality(child.lua_get('_G.MiniIcons ~= nil'), true) end)

  it('stands in for nvim-web-devicons', function()
    expect.equality(child.lua_get('package.loaded["nvim-web-devicons"] == nil'), true)
    local icon = child.lua_get('require("nvim-web-devicons").get_icon("init.lua")')
    expect.equality(icon, child.lua_get('MiniIcons.get("file", "init.lua")'))
  end)
end)

describe('statusline and tabline', function()
  it(
    'draws the statusline with mini.statusline',
    function() expect.equality(child.o.statusline:find('MiniStatusline', 1, true) ~= nil, true) end
  )

  it(
    'draws the tabline with mini.tabline',
    function() expect.equality(child.o.tabline:find('MiniTabline', 1, true) ~= nil, true) end
  )
end)

describe('clue', function()
  it('triggers on the decided keys', function()
    local triggers = child.lua_get('MiniClue.config.triggers')
    expect.equality(triggers, {
      { mode = { 'n', 'x' }, keys = '<Leader>' },
      { mode = { 'n', 'x' }, keys = 'g' },
      { mode = { 'n', 'x' }, keys = 'z' },
      { mode = 'n', keys = '[' },
      { mode = 'n', keys = ']' },
      { mode = { 'n', 'x' }, keys = "'" },
      { mode = { 'n', 'x' }, keys = '`' },
      { mode = { 'n', 'x' }, keys = '"' },
      { mode = 'i', keys = '<C-r>' },
      { mode = 'n', keys = '<C-w>' },
    })
  end)

  -- Both directions of drift: a prefix with mappings under it but no label, and a label left behind after its
  -- mappings went. Some groups are only mapped buffer-locally (gitsigns' <leader>gh, the LSP's <leader>c keys), so
  -- this runs in a git repo buffer with a fake language server attached.
  it('labels every prefix that has mappings, and only those', function()
    edit_git_buffer_with_lsp()
    local drift = child.lua([[
      -- Keys as a list of keytrans keys: '<Leader>gh' -> { '<Space>', 'g', 'h' }. keytrans writes a literal '<' as
      -- '<lt>', so every '<' starts a key name.
      local function split(keys)
        local ret, s, i = {}, vim.fn.keytrans(keys), 1
        while i <= #s do
          local j = s:sub(i, i) == '<' and s:find('>', i, true) or i
          table.insert(ret, s:sub(i, j))
          i = j + 1
        end
        return ret
      end
      local leader = split(vim.keycode('<Leader>'))[1]
      -- The groups under test: <Leader> plus at least one key, and gs.
      local function grouped(keys) return #keys >= 2 and (keys[1] == leader or keys[1] .. keys[2] == 'gs') end

      -- Labels by mode, keyed by their keys joined back up.
      local labels, used = { n = {}, x = {} }, {}
      local function walk(clues)
        for _, clue in ipairs(clues) do
          if clue.keys == nil then
            walk(clue)
          else
            local keys = split(vim.keycode(clue.keys))
            for _, mode in ipairs(type(clue.mode) == 'table' and clue.mode or { clue.mode }) do
              if labels[mode] and grouped(keys) then
                labels[mode][table.concat(keys)] = true
                used[table.concat(keys)] = false
              end
            end
          end
        end
      end
      walk(MiniClue.config.clues)

      -- Every group a mapping sits inside (its keys minus the last, down to two keys) needs a label in that mode.
      -- A prefix that is a mapping itself (mini.surround's gsd, under gsdl and gsdn) shows its own desc instead.
      local unlabelled = {}
      for mode, mode_labels in pairs(labels) do
        local maps = vim.list_extend(vim.api.nvim_get_keymap(mode), vim.api.nvim_buf_get_keymap(0, mode))
        local mapped = {}
        for _, map in ipairs(maps) do
          mapped[table.concat(split(map.lhsraw))] = true
        end
        for _, map in ipairs(maps) do
          local keys = split(map.lhsraw)
          for len = 2, #keys - 1 do
            local prefix = vim.list_slice(keys, 1, len)
            local group = table.concat(prefix)
            if mode_labels[group] then
              used[group] = true
            elseif grouped(prefix) and not mapped[group] then
              unlabelled[mode .. ' ' .. group] = map.lhs
            end
          end
        end
      end

      -- A label is left behind when none of its modes has a mapping under it.
      local unused = {}
      for group, is_used in pairs(used) do
        if not is_used then table.insert(unused, group) end
      end
      table.sort(unused)
      return { labels = vim.tbl_count(used), unlabelled = unlabelled, unused = unused }
    ]])
    expect.no_equality(drift.labels, 0)
    expect.equality(drift.unlabelled, {})
    expect.equality(drift.unused, {})
  end)

  it('labels the groups the Features declare', function()
    local result = child.lua([[
      -- The labelled <Leader> and gs groups, wherever they sit in the (nestable) clue list. mini's gen_clues label
      -- groups of their own (gr, zu, <C-w>g), outside these.
      local function grouped(keys) return keys:find('^<Leader>') ~= nil or keys:find('^gs') ~= nil end
      local groups = {}
      local function walk(clues)
        for _, clue in ipairs(clues) do
          if clue.keys == nil then
            walk(clue)
          elseif grouped(clue.keys) and type(clue.desc) == 'string' and clue.desc:sub(1, 1) == '+' then
            groups[clue.keys] = { clue.mode, clue.desc }
          end
        end
      end
      walk(MiniClue.config.clues)
      local declared = {}
      for keys, label in pairs(require('config.features').clues()) do
        declared[keys] = { { 'n', 'x' }, '+' .. label }
      end
      return { groups = groups, declared = declared }
    ]])
    expect.no_equality(result.declared, {})
    expect.equality(result.groups, result.declared)
  end)

  -- A trigger only skips 'timeoutlen' while it's the newest buffer-local map with its keys: :nmap lists it first.
  ---@param keys string
  local function first_nmap(keys) return child.cmd_capture('nmap ' .. keys):match('^%s*n%s+(%S+)') end

  it('puts the triggers back in front of later buffer-local maps once idle', function()
    edit_git_buffer_with_lsp()
    child.cmd('doautocmd CursorHold')
    for _, keys in ipairs({ '<Space>', 'g', ']', '[' }) do
      expect.equality({ keys, first_nmap(keys) }, { keys, keys })
    end
  end)

  it('leaves unlisted buffers without triggers once idle', function()
    child.api.nvim_set_current_buf(child.api.nvim_create_buf(false, true))
    child.cmd('doautocmd CursorHold')
    expect.equality(child.fn.maparg(' ', 'n'), '')
  end)

  it(
    'maps the triggers in the current buffer',
    function() expect.equality(child.lua_get('vim.fn.maparg(" ", "n", false, true).buffer'), 1) end
  )
end)

describe('toggles', function()
  it('maps the ui toggles', function()
    local expected = {
      { 'n', '<Space>us', 'Toggle Spelling' },
      { 'n', '<Space>uw', 'Toggle Wrap' },
      { 'n', '<Space>uL', 'Toggle Relative Number' },
      { 'n', '<Space>ul', 'Toggle Line Numbers' },
      { 'n', '<Space>ud', 'Toggle Diagnostics' },
      { 'n', '<Space>uh', 'Toggle Inlay Hints' },
      { 'n', '<Space>uc', 'Toggle Conceal Level' },
      { 'n', '<Space>uA', 'Toggle Tabline' },
      { 'n', '<Space>uT', 'Toggle Treesitter Highlight' },
      { 'n', '<Space>ub', 'Toggle Dark Background' },
    }
    for _, m in ipairs(expected) do
      expect.equality({ m[1], m[2], helpers.desc(child, m[1], m[2]) }, m)
    end
  end)

  it('flips options through the leader trigger', function()
    child.type_keys(' us')
    expect.equality(child.wo.spell, true)
    child.type_keys(' us')
    expect.equality(child.wo.spell, false)

    child.type_keys(' uw')
    expect.equality(child.wo.wrap, true)
    child.type_keys(' uw')
    expect.equality(child.wo.wrap, false)

    local tabline = child.o.showtabline
    child.type_keys(' uA')
    expect.equality(child.o.showtabline, 0)
    child.type_keys(' uA')
    expect.equality(child.o.showtabline, tabline)

    local background = child.o.background
    child.type_keys(' ub')
    expect.equality(child.o.background, background == 'dark' and 'light' or 'dark')
  end)
end)
