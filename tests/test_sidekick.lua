local expect = MiniTest.expect
local child = require('tests.helpers').new_config_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

local function desc(mode, lhs)
  return child.lua('local lhs, mode = ...; return vim.fn.maparg(lhs, mode, false, true).desc', { lhs, mode })
end

-- Replace sidekick.cli functions with recorders of their arguments, so keymaps open no CLI.
local function record(names)
  child.lua(
    [=[
    _G.calls = {}
    local cli = require('sidekick.cli')
    for _, name in ipairs(...) do
      cli[name] = function(...) table.insert(_G.calls, { name, ... }) end
    end
  ]=],
    { names }
  )
end

local function calls() return child.lua_get('_G.calls') end

describe('sidekick', function()
  it('is set up for the CLI only: no NES, no Copilot status, no Copilot LSP', function()
    local config = child.lua_get([[(function()
      local c = require('sidekick.config')
      return { nes = c.nes.enabled, status = c.copilot.status.enabled, mux = c.cli.mux.enabled }
    end)()]])
    expect.equality(config, { nes = false, status = false, mux = false })
    expect.equality(child.lua_get('vim.lsp.is_enabled("copilot")'), false)
    expect.equality(child.o.autoread, true)
  end)

  it('maps <c-.> and the <leader>a keys', function()
    local expected = {
      { 'n', '<C-.>', 'Sidekick Focus' },
      { 't', '<C-.>', 'Sidekick Focus' },
      { 'i', '<C-.>', 'Sidekick Focus' },
      { 'x', '<C-.>', 'Sidekick Focus' },
      { 'n', '<Space>aa', 'Sidekick Toggle CLI' },
      { 'n', '<Space>as', 'Select CLI' },
      { 'n', '<Space>ad', 'Detach a CLI Session' },
      { 'n', '<Space>at', 'Send This' },
      { 'x', '<Space>at', 'Send This' },
      { 'n', '<Space>af', 'Send File' },
      { 'x', '<Space>av', 'Send Visual Selection' },
      { 'n', '<Space>ap', 'Sidekick Select Prompt' },
      { 'x', '<Space>ap', 'Sidekick Select Prompt' },
      { 'n', '<Space>ac', 'Sidekick Claude' },
      { 'n', '<Space>ao', 'Sidekick opencode' },
    }
    for _, m in ipairs(expected) do
      expect.equality({ m[1], m[2], desc(m[1], m[2]) }, m)
    end
    -- No NES keys.
    expect.equality(child.fn.maparg('<Tab>', 'n'), '')
    expect.equality(child.fn.maparg('<Space>uN', 'n'), '')
  end)

  it('calls sidekick.cli from the normal-mode keys', function()
    record({ 'focus', 'toggle', 'select', 'close', 'send', 'prompt' })
    child.type_keys('<C-.>', ' aa', ' as', ' ad', ' at', ' af', ' ap', ' ac', ' ao')
    expect.equality(calls(), {
      { 'focus' },
      { 'toggle' },
      { 'select', { filter = { installed = true } } },
      { 'close' },
      { 'send', { msg = '{this}' } },
      { 'send', { msg = '{file}' } },
      { 'prompt' },
      { 'toggle', { name = 'claude', focus = true } },
      { 'toggle', { name = 'opencode', focus = true } },
    })
  end)

  it('sends the visual selection', function()
    record({ 'send' })
    child.type_keys('v', ' av')
    expect.equality(calls(), { { 'send', { msg = '{selection}' } } })
  end)
end)
