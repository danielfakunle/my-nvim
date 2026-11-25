local expect = MiniTest.expect
local child = require('tests.helpers').new_config_neovim()

-- blink.cmp finishes setup() (keymaps, completion) only after its async fuzzy binary check. Wait for it.
local function wait_ready()
  return child.lua_get(
    [[vim.wait(5000, function() return require('blink.cmp.fuzzy').implementation_type == 'rust' end)]]
  )
end

before_each(function()
  child.setup()
  expect.equality(wait_ready(), true)
end)

teardown(function() child.stop() end)

-- A file buffer holding lines (blink's buffer source skips 'buftype' buffers), with 'filetype' ft. No real server
-- starts for it (tests/helpers.lua).
local function scratch(lines, ft)
  child.cmd('edit ' .. vim.fn.fnameescape(vim.fn.tempname()))
  child.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  if ft then child.bo.filetype = ft end
end

-- Open a new line, type text, and wait for the completion menu.
local function complete(text)
  child.type_keys('G', 'o', text)
  return child.lua_get([[vim.wait(2000, function() return require('blink.cmp').is_menu_visible() end)]])
end

describe('blink.cmp', function()
  it(
    'uses the prebuilt fuzzy binary, offline',
    function() expect.equality(child.lua_get([[require('blink.cmp.fuzzy').implementation_type]]), 'rust') end
  )

  it('completes from lsp, path, snippets and buffer only', function()
    local config = child.lua_get([[(function()
      local c = require('blink.cmp.config')
      return { sources = c.sources.default, snippets = c.snippets.preset }
    end)()]])
    expect.equality(config, { sources = { 'lsp', 'path', 'snippets', 'buffer' }, snippets = 'default' })
  end)

  it('accepts the selected item with <CR>', function()
    scratch({ 'hello_world' })
    expect.equality(complete('hello_w'), true)
    expect.equality(child.lua_get([[require('blink.cmp').is_ghost_text_visible()]]), false)
    child.type_keys('<CR>')
    expect.equality(child.api.nvim_get_current_line(), 'hello_world')
  end)

  it('selects and accepts with <C-y>', function()
    scratch({ 'hello_world' })
    expect.equality(complete('hello_w'), true)
    child.type_keys('<C-y>')
    expect.equality(child.api.nvim_get_current_line(), 'hello_world')
  end)

  it('expands friendly-snippets with vim.snippet', function()
    scratch({}, 'lua')
    expect.equality(complete('fori'), true)
    child.type_keys('<C-y>')
    expect.equality(child.api.nvim_get_current_line(), 'for i, x in ipairs(t) do')
    expect.equality(child.lua_get('vim.snippet.active()'), true)
  end)

  it('advertises completion to LSP servers and keeps the file-rename capabilities', function()
    local caps = child.lua_get([[vim.lsp.config['*'].capabilities]])
    expect.equality(caps.textDocument.completion.completionItem.snippetSupport, true)
    expect.equality(caps.workspace.fileOperations, { didRename = true, willRename = true })
  end)
end)
