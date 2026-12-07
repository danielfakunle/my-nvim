-- Start screen: mini.starter (from mini.nvim), shown when Neovim starts with nothing to open.

local function setup()
  local starter = require('mini.starter')

  -- An item that presses a keymap defined elsewhere, so what it does stays in one place. The query is cleared first:
  -- cancelling a picker comes back to a start screen with every item active.
  local function item(section, name, lhs)
    local function action()
      starter.set_query('')
      vim.api.nvim_feedkeys(vim.keycode(lhs), 'm', false)
    end
    return { section = section, name = name, action = action }
  end

  starter.setup({
    -- Every name starts with a different letter, so one key runs an item: no need for the footer's query help or the
    -- query messages.
    evaluate_single = true,
    footer = '',
    silent = true,
    items = {
      item('Files', 'Find file', '<Leader>ff'),
      item('Files', 'Grep', '<Leader>sg'),
      item('Files', 'Recent files', '<Leader>fr'),
      item('Files', 'Explorer', '<Leader>eE'),
      item('Files', 'New file', '<Leader>fn'),
      item('Sessions', 'Session restore', '<Leader>qs'),
      item('Sessions', 'Last session', '<Leader>ql'),
      item('Neovim', 'Config files', '<Leader>fc'),
      item('Neovim', 'Quit', '<Leader>qq'),
    },
  })
end

---@type config.Feature
return { setup = setup }
