-- Textobjects: mini.ai (from mini.nvim) selects, nvim-treesitter-textobjects (main) supplies the `textobjects`
-- queries and the ]f/]c/]a moves. See "Treesitter extras and remaining LazyVim core".

local function setup()
  -- a/i objects, LazyVim's set. Treesitter ones read the `textobjects` queries the plugin above ships.
  local ai = require('mini.ai')
  local ts = ai.gen_spec.treesitter
  ai.setup({
    n_lines = 500,
    custom_textobjects = {
      o = ts({ -- code block
        a = { '@block.outer', '@conditional.outer', '@loop.outer' },
        i = { '@block.inner', '@conditional.inner', '@loop.inner' },
      }),
      f = ts({ a = '@function.outer', i = '@function.inner' }),
      c = ts({ a = '@class.outer', i = '@class.inner' }),
      t = { '<([%p%w]-)%f[^<%w][^<>]->.-</%1>', '^<.->().*()</[^/]->$' }, -- tag
      d = { '%f[%d]%d+' }, -- digits
      e = { -- word with case
        { '%u[%l%d]+%f[^%l%d]', '%f[%S][%l%d]+%f[^%l%d]', '%f[%P][%l%d]+%f[^%l%d]', '^[%l%d]+%f[^%l%d]' },
        '^().*()$',
      },
      g = require('mini.extra').gen_ai_spec.buffer(),
      u = ai.gen_spec.function_call(), -- usage
      U = ai.gen_spec.function_call({ name_pattern = '[%w_]' }), -- usage, without dot in the name
    },
    -- Off so 0.12's visual an/in (select parent/child node) stay; the default search already looks ahead.
    mappings = { around_next = '', inside_next = '', around_last = '', inside_last = '' },
  })

  -- Moves, buffer-local where the filetype has a `textobjects` query. On the plugin's defaults (moves set jumps).
  local move = require('nvim-treesitter-textobjects.move')

  local objects = {
    f = { query = '@function.outer', name = 'Function' },
    c = { query = '@class.outer', name = 'Class' },
    a = { query = '@parameter.inner', name = 'Parameter' },
  }
  local directions = {
    { bracket = ']', name = 'Next', start = 'goto_next_start', finish = 'goto_next_end' },
    { bracket = '[', name = 'Prev', start = 'goto_previous_start', finish = 'goto_previous_end' },
  }

  ---@param buf integer
  local function map_moves(buf)
    for key, object in pairs(objects) do
      for _, dir in ipairs(directions) do
        for _, at_end in ipairs({ false, true }) do
          local lhs = dir.bracket .. (at_end and key:upper() or key)
          local method = at_end and dir.finish or dir.start
          vim.keymap.set({ 'n', 'x', 'o' }, lhs, function()
            -- In a diff, ]c and [c stay the builtin diff-hunk motions (]C and [C have no builtin).
            if (lhs == ']c' or lhs == '[c') and vim.wo.diff then return vim.cmd.normal({ lhs, bang = true }) end
            move[method](object.query, 'textobjects')
          end, {
            buffer = buf,
            silent = true,
            desc = ('%s %s %s'):format(dir.name, object.name, at_end and 'End' or 'Start'),
          })
        end
      end
    end
  end

  vim.api.nvim_create_autocmd('FileType', {
    group = vim.api.nvim_create_augroup('config_textobjects', { clear = true }),
    callback = function(ev)
      local lang = vim.treesitter.language.get_lang(ev.match) or ev.match
      if vim.treesitter.language.add(lang) and require('plugins.treesitter').has_query(lang, 'textobjects') then
        map_moves(ev.buf)
      end
    end,
  })
end

---@type config.Feature
return { setup = setup }
