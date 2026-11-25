local expect = MiniTest.expect
local child = require('tests.helpers').new_config_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

describe('markdown', function()
  it('enables markdown-oxide with dynamic file-watch registration', function()
    expect.equality(child.lua_get('vim.lsp.is_enabled("markdown_oxide")'), true)
    expect.equality(
      child.lua_get('vim.lsp.config.markdown_oxide.capabilities.workspace.didChangeWatchedFiles.dynamicRegistration'),
      true
    )
    -- lspconfig's daily-note commands stay.
    expect.equality(child.lua_get('type(vim.lsp.config.markdown_oxide.on_attach)'), 'function')
    expect.equality(child.lua_get('vim.lsp.config.markdown_oxide.filetypes'), { 'markdown' })
  end)

  it(
    'renders markdown and mdx with render-markdown',
    function() expect.equality(child.lua_get('require("render-markdown.state").file_types'), { 'markdown', 'mdx' }) end
  )

  it('toggles rendering on <leader>um', function()
    expect.equality(child.lua_get('vim.fn.maparg(" um", "n", false, true).desc'), 'Toggle Render Markdown')
    child.lua('vim.api.nvim_feedkeys(vim.keycode("<leader>um"), "x", false)')
    expect.equality(child.lua_get('require("render-markdown.state").enabled'), false)
  end)

  it('formats markdown and mdx with the oxfmt/Prettier rule', function()
    for _, ft in ipairs({ 'markdown', 'mdx' }) do
      local same =
        child.lua_get('require("conform").formatters_by_ft[...] == require("util.web_format").formatters', { ft })
      expect.equality({ ft, same }, { ft, true })
    end
  end)
end)

-- gcc on a line of a new buffer of filetype ft, with treesitter on (plugins/treesitter.lua starts it).
local function comment_line(ft)
  child.cmd('enew')
  child.bo.filetype = ft
  child.api.nvim_buf_set_lines(0, 0, -1, false, { 'hello world' })
  expect.equality(child.lua_get('vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()] ~= nil'), true)
  child.type_keys('gcc')
  return child.api.nvim_get_current_line()
end

describe('comments', function()
  -- Both in one child: markdown and mdx share the markdown parser, and with it the filetypes 0.12's gc reads
  -- commentstrings from, so neither may pick up the other's.
  it('uses HTML comments in markdown and JSX comments in mdx', function()
    expect.equality(comment_line('markdown'), '<!-- hello world -->')
    expect.equality(comment_line('mdx'), '{/* hello world */}')
    expect.equality(comment_line('markdown'), '<!-- hello world -->')
  end)
end)

describe('mdx', function()
  it(
    'is its own filetype',
    function() expect.equality(child.lua_get('vim.filetype.match({ filename = "a.mdx" })'), 'mdx') end
  )

  it(
    'uses the markdown parser',
    function() expect.equality(child.lua_get('vim.treesitter.language.get_lang("mdx")'), 'markdown') end
  )

  -- An unnamed buffer: no server has a root for it (markdown-oxide only takes markdown, tailwind needs a file).
  it('comments with JSX comments, wraps and spell-checks', function()
    child.bo.filetype = 'mdx'
    expect.equality(child.bo.commentstring, '{/* %s */}')
    expect.equality(child.wo.wrap, true)
    expect.equality(child.wo.spell, true)
    expect.equality(child.lua_get('#vim.lsp.get_clients({ bufnr = 0 })'), 0)
  end)
end)
