local expect = MiniTest.expect
local child = require('tests.helpers').new_config_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

describe('options', function()
  it('sets leader keys', function()
    expect.equality(child.g.mapleader, ' ')
    expect.equality(child.g.maplocalleader, '\\')
  end)

  it('sets the decided values', function()
    local expected = {
      number = true,
      relativenumber = true,
      mouse = 'a',
      ignorecase = true,
      smartcase = true,
      expandtab = true,
      shiftwidth = 2,
      tabstop = 2,
      shiftround = true,
      smartindent = true,
      signcolumn = 'yes',
      cursorline = true,
      list = true,
      wrap = false,
      linebreak = true,
      smoothscroll = true,
      scrolloff = 4,
      sidescrolloff = 8,
      splitright = true,
      splitbelow = true,
      splitkeep = 'screen',
      winminwidth = 5,
      winborder = 'rounded',
      laststatus = 3,
      showmode = false,
      ruler = false,
      undofile = true,
      undolevels = 10000,
      updatetime = 200,
      confirm = true,
      sessionoptions = 'buffers,curdir,folds,help,skiprtp,tabpages,winsize',
      virtualedit = 'block',
      jumpoptions = 'clean,view',
      pumheight = 10,
      wildmode = 'longest:full,full',
      foldmethod = 'indent',
      foldlevel = 99,
      foldtext = '',
      fillchars = 'diff:╱,eob: ,fold: ,foldsep: ',
    }
    for name, value in pairs(expected) do
      expect.equality({ name, child.o[name] }, { name, value })
    end
  end)

  it('quiets the decided shortmess flags', function()
    local shortmess = child.o.shortmess
    for _, flag in ipairs({ 'W', 'I', 'c', 'C' }) do
      expect.equality(shortmess:find(flag, 1, true) ~= nil, true)
    end
  end)

  it('greps with rg, respecting .gitignore', function()
    if vim.fn.executable('rg') == 0 then MiniTest.skip('rg is not installed') end
    expect.equality(child.o.grepprg, 'rg --vimgrep')
  end)

  it(
    'uses the system clipboard only outside SSH',
    function() expect.equality(child.o.clipboard, vim.env.SSH_CONNECTION and '' or 'unnamedplus') end
  )
end)
