-- Git: gitsigns (hunks, signs, blame) and the Snacks git tools (lazygit, git pickers, gitbrowse).
-- Keymaps from "Keymap port from LazyVim". lazygit and gh are external tools, expected on the system.

local function setup()
  local Snacks = require('snacks')
  local gitsigns = require('gitsigns')
  local root = require('util.root')

  local map = vim.keymap.set

  -- Hunk keys, buffer-local in every buffer gitsigns attaches to.
  ---@param buf integer
  local function on_attach(buf)
    local function bmap(mode, lhs, rhs, desc) map(mode, lhs, rhs, { buffer = buf, desc = desc, silent = true }) end

    -- In a diff, ]h and [h follow the diff's hunks (]c, [c) instead of git's.
    local function nav(key, target)
      return function()
        if vim.wo.diff then
          vim.cmd.normal({ key, bang = true })
        else
          gitsigns.nav_hunk(target)
        end
      end
    end

    bmap('n', ']h', nav(']c', 'next'), 'Next Hunk')
    bmap('n', '[h', nav('[c', 'prev'), 'Prev Hunk')
    bmap('n', ']H', function() gitsigns.nav_hunk('last') end, 'Last Hunk')
    bmap('n', '[H', function() gitsigns.nav_hunk('first') end, 'First Hunk')
    bmap({ 'n', 'x' }, '<leader>ghs', ':Gitsigns stage_hunk<CR>', 'Stage Hunk')
    bmap({ 'n', 'x' }, '<leader>ghr', ':Gitsigns reset_hunk<CR>', 'Reset Hunk')
    bmap('n', '<leader>ghS', gitsigns.stage_buffer, 'Stage Buffer')
    -- undo_stage_hunk is deprecated: stage_hunk on a staged hunk unstages it.
    bmap('n', '<leader>ghu', gitsigns.stage_hunk, 'Undo Stage Hunk')
    bmap('n', '<leader>ghR', gitsigns.reset_buffer, 'Reset Buffer')
    bmap('n', '<leader>ghp', gitsigns.preview_hunk_inline, 'Preview Hunk Inline')
    bmap('n', '<leader>ghb', function() gitsigns.blame_line({ full = true }) end, 'Blame Line')
    bmap('n', '<leader>ghB', function() gitsigns.blame() end, 'Blame Buffer')
    bmap('n', '<leader>ghd', gitsigns.diffthis, 'Diff This')
    bmap('n', '<leader>ghD', function() gitsigns.diffthis('~') end, 'Diff This ~')
    bmap({ 'o', 'x' }, 'ih', ':<C-U>Gitsigns select_hunk<CR>', 'Select Hunk')

    -- mini.clue's triggers (<Space>, ], [) are buffer-local <nowait> maps, which only skip 'timeoutlen' while
    -- they're the newest buffer-local maps with their first key. gitsigns attaches after mini.clue has mapped the
    -- buffer, so remake them.
    require('mini.clue').ensure_buf_triggers(buf)
  end

  gitsigns.setup({
    signs = {
      add = { text = '▎' },
      change = { text = '▎' },
      delete = { text = '' },
      topdelete = { text = '' },
      changedelete = { text = '▎' },
      untracked = { text = '▎' },
    },
    signs_staged = {
      add = { text = '▎' },
      change = { text = '▎' },
      delete = { text = '' },
      topdelete = { text = '' },
      changedelete = { text = '▎' },
    },
    on_attach = on_attach,
  })

  Snacks.toggle({
    name = 'Git Signs',
    get = function() return require('gitsigns.config').config.signcolumn end,
    set = function(state) gitsigns.toggle_signs(state) end,
  }):map('<leader>uG')

  -- Lazygit and the log open at the repo containing root(); the (cwd) variants at the cwd.
  local picker = Snacks.picker
  map('n', '<leader>gg', function() Snacks.lazygit({ cwd = root.git() }) end, { desc = 'Lazygit (Root Dir)' })
  map('n', '<leader>gG', function() Snacks.lazygit() end, { desc = 'Lazygit (cwd)' })
  map('n', '<leader>gl', function() picker.git_log({ cwd = root.git() }) end, { desc = 'Git Log' })
  map('n', '<leader>gL', function() picker.git_log() end, { desc = 'Git Log (cwd)' })
  map('n', '<leader>gb', function() picker.git_log_line() end, { desc = 'Git Blame Line' })
  map('n', '<leader>gf', function() picker.git_log_file() end, { desc = 'Git Current File History' })
  map('n', '<leader>gd', function() picker.git_diff() end, { desc = 'Git Diff (hunks)' })
  map(
    'n',
    '<leader>gD',
    function() picker.git_diff({ base = 'origin', group = true }) end,
    { desc = 'Git Diff (origin)' }
  )
  map('n', '<leader>gs', function() picker.git_status() end, { desc = 'Git Status' })
  map('n', '<leader>gS', function() picker.git_stash() end, { desc = 'Git Stash' })
  map('n', '<leader>gi', function() picker.gh_issue() end, { desc = 'GitHub Issues (open)' })
  map('n', '<leader>gI', function() picker.gh_issue({ state = 'all' }) end, { desc = 'GitHub Issues (all)' })
  map('n', '<leader>gp', function() picker.gh_pr() end, { desc = 'GitHub Pull Requests (open)' })
  map('n', '<leader>gP', function() picker.gh_pr({ state = 'all' }) end, { desc = 'GitHub Pull Requests (all)' })
  map({ 'n', 'x' }, '<leader>gB', function() Snacks.gitbrowse() end, { desc = 'Git Browse (open)' })
  map({ 'n', 'x' }, '<leader>gY', function()
    Snacks.gitbrowse({ open = function(url) vim.fn.setreg('+', url) end, notify = false })
  end, { desc = 'Git Browse (copy)' })
end

---@type config.Feature
return {
  name = 'Git',
  clues = { ['<Leader>g'] = 'git', ['<Leader>gh'] = 'hunks' },
  tools = {
    { 'lazygit', brew = 'lazygit', version = true },
    { 'gh', brew = 'gh', version = true, note = 'GitHub issue and PR pickers' },
  },
  setup = setup,
}
