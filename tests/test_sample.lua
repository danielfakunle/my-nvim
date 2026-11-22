local expect = MiniTest.expect
local child = require('tests.helpers').new_clean_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

describe('sample', function()
  it('works', function()
    local output = child.cmd_capture('echo "Hello, world!"')
    expect.equality(output, 'Hello, world!')
  end)
end)
