local expect = MiniTest.expect
local helpers = require('tests.helpers')
local child = helpers.new_config_neovim()
local clean = helpers.new_clean_neovim()

before_each(function() child.setup() end)

teardown(function()
  child.stop()
  clean.stop()
end)

local function desc(mode, lhs)
  return child.lua('local lhs, mode = ...; return vim.fn.maparg(lhs, mode, false, true).desc', { lhs, mode })
end

-- Highlighted text and its group in the current buffer, once mini.hipatterns has drawn `count` of them.
local function highlights(count)
  -- update() draws through a timer and scheduled callbacks, so a read right after it can miss some keywords.
  return child.lua(
    [[
    local count = ...
    MiniHipatterns.update()
    vim.wait(1000, function() return #MiniHipatterns.get_matches() >= count end)
    local ret = {}
    for _, m in ipairs(MiniHipatterns.get_matches()) do
      local text = vim.api.nvim_buf_get_text(0, m.lnum - 1, m.col - 1, m.end_lnum - 1, m.end_col - 1, {})[1]
      table.insert(ret, { text, m.hl_group })
    end
    return ret
  ]],
    { count }
  )
end

describe('ts-comments', function()
  -- 0.12's gc only knows one commentstring per language, so it would wrap this line in // instead.
  it('uncomments a /* */ line in TypeScript with gcc', function()
    child.cmd('setfiletype typescript')
    child.api.nvim_buf_set_lines(0, 0, -1, false, { 'const a = 1', '/* const b = 2 */' })
    child.api.nvim_win_set_cursor(0, { 2, 0 })
    child.type_keys('gcc')
    expect.equality(child.api.nvim_buf_get_lines(0, 1, 2, false), { 'const b = 2' })
  end)

  -- plugins/comments.lua relies on this: 0.12's gc reads JSX's commentstring from the query metadata, not ts-comments.
  it("gets JSX's commentstring from nvim-treesitter's query metadata", function()
    child.cmd('setfiletype typescriptreact')
    child.api.nvim_buf_set_lines(0, 0, -1, false, { 'const a = (', '  <div>', '    <span />', '  </div>', ')' })
    local found = child.lua_get([[(function()
      vim.treesitter.get_parser(0):parse(true)
      for _, cap in ipairs(vim.treesitter.get_captures_at_pos(0, 2, 4)) do
        local cs = cap.metadata['bo.commentstring'] or (cap.metadata[cap.id] or {})['bo.commentstring']
        if cs then return cs end
      end
    end)()]])
    expect.equality(found, '{/* %s */}')
  end)

  it('comments JSX in tsx with gcc', function()
    child.cmd('setfiletype typescriptreact')
    child.api.nvim_buf_set_lines(0, 0, -1, false, { 'const a = (', '  <div>', '    <span />', '  </div>', ')' })
    child.api.nvim_win_set_cursor(0, { 3, 4 })
    child.type_keys('gcc')
    expect.equality(child.api.nvim_buf_get_lines(0, 2, 3, false), { '    {/* <span /> */}' })
  end)
end)

describe('TODO highlights', function()
  it('highlights each keyword followed by a colon with its mini.hipatterns group', function()
    child.api.nvim_buf_set_lines(0, 0, -1, false, {
      '-- TODO: a FIX: b FIXME: c HACK: d',
      '-- WARN: e PERF: f NOTE: g TEST: h',
    })
    local found = {}
    for _, h in ipairs(highlights(8)) do
      found[h[1]] = h[2]
    end
    expect.equality(found, {
      FIX = 'MiniHipatternsFixme',
      FIXME = 'MiniHipatternsFixme',
      HACK = 'MiniHipatternsHack',
      WARN = 'MiniHipatternsHack',
      TODO = 'MiniHipatternsTodo',
      NOTE = 'MiniHipatternsNote',
      PERF = 'MiniHipatternsNote',
      TEST = 'MiniHipatternsNote',
    })
  end)

  it('skips a keyword without a colon or inside a word', function()
    child.api.nvim_buf_set_lines(0, 0, -1, false, { 'local TEST = 1', 'x_TODO: MYNOTE: TODOS:' })
    expect.equality(highlights(0), {})
  end)
end)

describe('TODO search', function()
  -- Record the grep instead of opening it. With no file in the buffer, root() is the cwd.
  before_each(
    function()
      child.lua([[
      _G.calls = {}
      require('snacks').picker.grep = function(opts) table.insert(_G.calls, opts) end
    ]])
    end
  )

  it('maps <leader>st and <leader>sT', function()
    expect.equality(desc('n', '<Space>st'), 'Todo')
    expect.equality(desc('n', '<Space>sT'), 'Todo/Fix/Fixme')
  end)

  it('greps every keyword from root() with <leader>st', function()
    child.type_keys(' st')
    expect.equality(child.lua_get('_G.calls'), {
      {
        cwd = child.fn.getcwd(),
        search = '\\b(FIX|FIXME|HACK|NOTE|PERF|TEST|TODO|WARN):',
        regex = true,
        live = false,
        title = 'Todo',
      },
    })
  end)

  it('greps TODO, FIX and FIXME from root() with <leader>sT', function()
    child.type_keys(' sT')
    expect.equality(child.lua_get('_G.calls'), {
      {
        cwd = child.fn.getcwd(),
        search = '\\b(FIX|FIXME|TODO):',
        regex = true,
        live = false,
        title = 'Todo/Fix/Fixme',
      },
    })
  end)

  it('reads the keywords and their pattern without setup', function()
    clean.setup()
    local result = clean.lua([[
      local comments = require('plugins.comments')
      return { comments.keywords.TODO, comments.pattern({ 'TODO', 'FIX' }), MiniHipatterns == nil }
    ]])
    expect.equality(result, { 'MiniHipatternsTodo', '\\b(FIX|TODO):', true })
  end)

  it('finds keywords in a file with that pattern', function()
    if vim.fn.executable('rg') == 0 then MiniTest.skip('rg is not installed') end
    local pattern =
      child.lua_get([[require('plugins.comments').pattern(vim.tbl_keys(require('plugins.comments').keywords))]])
    local file = child.fn.tempname()
    child.fn.writefile({ '// TODO: yes', 'const TEST = 1', 'x_FIX: no', '# NOTE: yes' }, file)
    local out = vim.fn.systemlist({ 'rg', '--no-filename', '--', pattern, file })
    expect.equality(out, { '// TODO: yes', '# NOTE: yes' })
  end)
end)
