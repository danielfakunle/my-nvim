local expect = MiniTest.expect
local helpers = require('tests.helpers')
local child = helpers.new_config_neovim()
local clean = helpers.new_clean_neovim()

before_each(function() child.setup() end)

teardown(function()
  child.stop()
  clean.stop()
end)

describe('markdown', function()
  it('declares its server, formatters, parsers and tool, and does nothing when required', function()
    clean.setup()
    local declared = clean.lua([[
      local markdown = require('plugins.lang.markdown')
      return {
        servers = vim.tbl_keys(markdown.servers),
        formatters = markdown.formatters,
        parsers = markdown.parsers,
        tools = vim.tbl_map(function(tool) return tool[1] end, markdown.tools),
        setup = type(markdown.setup),
        enabled = vim.lsp.is_enabled('markdown_oxide'),
        mdx = vim.filetype.match({ filename = 'a.mdx' }) or vim.NIL,
        mdx_lang = vim.treesitter.language.get_lang('mdx'),
        augroup = #vim.api.nvim_get_autocmds({ event = 'FileType', pattern = 'mdx' }),
        loaded = vim.tbl_filter(
          function(name) return package.loaded[name] ~= nil end,
          { 'plugins.formatting', 'render-markdown', 'snacks' }
        ),
      }
    ]])
    expect.equality(declared, {
      servers = { 'markdown_oxide' },
      formatters = { markdown = 'oxfmt_rule', mdx = 'oxfmt_rule' },
      parsers = { 'markdown', 'markdown_inline' },
      tools = { 'markdown-oxide' },
      setup = 'function',
      enabled = false,
      mdx = vim.NIL,
      mdx_lang = 'mdx',
      augroup = 0,
      loaded = {},
    })
  end)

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
      expect.equality(
        { ft, child.lua_get('require("plugins.formatting").registered()[...]', { ft }) },
        { ft, 'oxfmt_rule' }
      )
    end
  end)
end)

-- gcc on a line (default 'hello world') of a new buffer of filetype ft, with treesitter on (plugins/treesitter.lua
-- starts it).
local function comment_line(ft, line)
  child.cmd('enew')
  child.bo.filetype = ft
  child.api.nvim_buf_set_lines(0, 0, -1, false, { line or 'hello world' })
  expect.equality(child.lua_get('vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()] ~= nil'), true)
  child.type_keys('gcc')
  return child.api.nvim_get_current_line()
end

-- Each line in markdown, then mdx: a paragraph (its text is in the markdown_inline tree), then a thematic break and
-- an indented code block (only in the markdown tree).
local function expect_own_commentstrings()
  for _, case in ipairs({
    { line = 'hello world', markdown = '<!-- hello world -->', mdx = '{/* hello world */}' },
    { line = '---', markdown = '<!-- --- -->', mdx = '{/* --- */}' },
    { line = '    code', markdown = '    <!-- code -->', mdx = '    {/* code */}' },
  }) do
    for _, ft in ipairs({ 'markdown', 'mdx' }) do
      expect.equality({ ft, case.line, comment_line(ft, case.line) }, { ft, case.line, case[ft] })
    end
  end
end

describe('comments', function()
  -- Both in one child: markdown and mdx share the markdown parser, and with it the filetypes 0.12's gc reads
  -- commentstrings from, so neither may pick up the other's.
  it('uses HTML comments in markdown and JSX comments in mdx', function()
    expect.equality(comment_line('markdown'), '<!-- hello world -->')
    expect.equality(comment_line('mdx'), '{/* hello world */}')
    expect.equality(comment_line('markdown'), '<!-- hello world -->')
  end)

  -- get_filetypes('markdown') lists the filetypes in pairs() order, which changes from run to run; gc keeps the last
  -- one's commentstring. Pin the worst order for markdown: mdx last.
  it("uses each filetype's own comments whatever order the shared filetypes come in", function()
    child.lua([[
      local get_filetypes = vim.treesitter.language.get_filetypes
      vim.treesitter.language.get_filetypes = function(lang)
        local filetypes = get_filetypes(lang)
        if lang == 'markdown' then
          table.sort(filetypes, function(a, b) return a ~= 'mdx' and (b == 'mdx' or a < b) end)
        end
        return filetypes
      end
    ]])
    expect.equality(child.lua_get('vim.treesitter.language.get_filetypes("markdown")'), { 'markdown', 'pandoc', 'mdx' })
    expect_own_commentstrings()
  end)

  -- ts-comments answers nil for a filetype with no commentstring (pandoc, markdown_inline), where Neovim answers ''.
  -- With '', gc never falls back to the buffer's own commentstring, so markdown would get mdx's on every line. Turn
  -- the nils into '' under the markdown Feature's wrapper by setting it up again on top.
  it("uses each filetype's own comments when no filetype answers nil", function()
    child.lua([[
      local get_option = vim.filetype.get_option
      vim.filetype.get_option = function(...) return get_option(...) or '' end
      require('plugins.lang.markdown').setup()
    ]])
    expect_own_commentstrings()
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
