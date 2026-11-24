std = 'luajit'
codes = true
max_line_length = false

ignore = {
  "212/_.*",  -- unused argument, for vars with "_" prefix
  "214", -- used variable with unused hint ("_" prefix)
  "121", -- setting read-only global variable 'vim'
  "122", -- setting read-only field of global variable 'vim'
}

read_globals = {
  'vim',
  'MiniTest',
  'before_each',
  'after_each',
  'teardown',
  'describe',
  'it',
}


globals = {
  "vim.g",
  "vim.b",
  "vim.w",
  "vim.o",
  "vim.bo",
  "vim.wo",
  "vim.go",
  "vim.env",
  "_",
  "vim.opt",
}