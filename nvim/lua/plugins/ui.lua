-- UI shell: mini.icons, mini.statusline, mini.tabline and mini.clue (all from mini.nvim), plus the
-- Snacks.toggle UI keymaps. Colours come from the catppuccin plugin (init.lua). See "Keymap port from LazyVim".

local function setup()
  -- Icons. Plugins that ask for nvim-web-devicons get mini.icons' stand-in, built on first require.
  require('mini.icons').setup({
    file = {
      ['.keep'] = { glyph = '󰊢', hl = 'MiniIconsGrey' },
      ['devcontainer.json'] = { glyph = '', hl = 'MiniIconsAzure' },
    },
    filetype = {
      dotenv = { glyph = '', hl = 'MiniIconsYellow' },
    },
  })
  -- LuaLS also sees gitsigns' test suite (a library file) set this field, and calls it a duplicate.
  ---@diagnostic disable-next-line: duplicate-set-field
  package.preload['nvim-web-devicons'] = function()
    require('mini.icons').mock_nvim_web_devicons()
    return package.loaded['nvim-web-devicons']
  end

  -- Statusline (one global, 'laststatus' = 3) and a buffer line in the tabline.
  require('mini.statusline').setup()
  require('mini.tabline').setup()

  -- Keymap hints. Triggers open the clue window after 'delay'; keys reach mappings regardless of 'timeoutlen'.
  local clue = require('mini.clue')
  local both = { 'n', 'x' }

  -- Group labels come from the Features' Declarations (config/features.lua), next to the keymaps they describe.
  local groups = {}
  for keys, label in pairs(require('config.features').clues()) do
    table.insert(groups, { mode = both, keys = keys, desc = '+' .. label })
  end

  clue.setup({
    triggers = {
      { mode = both, keys = '<Leader>' },
      { mode = both, keys = 'g' },
      { mode = both, keys = 'z' },
      { mode = 'n', keys = '[' },
      { mode = 'n', keys = ']' },
      { mode = both, keys = "'" },
      { mode = both, keys = '`' },
      { mode = both, keys = '"' },
      { mode = 'i', keys = '<C-r>' },
      { mode = 'n', keys = '<C-w>' },
    },
    clues = {
      clue.gen_clues.g(),
      clue.gen_clues.z(),
      clue.gen_clues.windows({ submode_resize = true }),
      clue.gen_clues.registers(),
      clue.gen_clues.marks(),
      clue.gen_clues.square_brackets(),
      groups,
    },
    window = {
      delay = 300,
    },
  })

  -- Buffer-local maps made later, with no hook to follow (Snacks' LSP keymaps, set after a debounce and again when a
  -- server registers a capability), push the triggers back: put them in front once Neovim is idle. Only in listed
  -- buffers, the ones mini.clue maps itself.
  vim.api.nvim_create_autocmd('CursorHold', {
    group = vim.api.nvim_create_augroup('config_clue', { clear = true }),
    callback = function(ev)
      if vim.bo[ev.buf].buflisted then clue.ensure_buf_triggers(ev.buf) end
    end,
  })

  -- UI toggles. Autoformat (<leader>uf/uF) lives with formatting, gitsigns (<leader>uG) with git.
  local toggle = require('snacks.toggle')
  toggle.option('spell', { name = 'Spelling' }):map('<leader>us')
  toggle.option('wrap', { name = 'Wrap' }):map('<leader>uw')
  toggle.option('relativenumber', { name = 'Relative Number' }):map('<leader>uL')
  toggle.line_number():map('<leader>ul')
  toggle.diagnostics():map('<leader>ud')
  toggle.inlay_hints():map('<leader>uh')
  toggle
    .option('conceallevel', { off = 0, on = vim.o.conceallevel > 0 and vim.o.conceallevel or 2, name = 'Conceal Level' })
    :map('<leader>uc')
  toggle
    .option('showtabline', { off = 0, on = vim.o.showtabline > 0 and vim.o.showtabline or 2, name = 'Tabline' })
    :map('<leader>uA')
  toggle.treesitter():map('<leader>uT')
  toggle.option('background', { off = 'light', on = 'dark', name = 'Dark Background' }):map('<leader>ub')
end

---@type config.Feature
return {
  -- <leader>u holds most of the ui toggles. Core keymaps (config/keymaps.lua) aren't a Feature, so their own
  -- prefixes are labelled here, with mini.clue.
  clues = { ['<Leader>u'] = 'ui', ['<Leader><Tab>'] = 'tabs', ['<Leader>x'] = 'diagnostics/quickfix' },
  setup = setup,
}
