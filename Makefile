DEPS_DIR := deps
MINI_DIR := $(DEPS_DIR)/mini.nvim
XDG_DIR := $(DEPS_DIR)/xdg

.PHONY: install install_mini install_pack require_deps clean_state clean test test_file lint typecheck check format format_fix

install: install_mini install_pack

# The test runner, at the lockfile's mini.nvim revision. Needs the network.
install_mini:
	test -d $(MINI_DIR) || { mkdir -p $(DEPS_DIR) && git clone --filter=blob:none https://github.com/nvim-mini/mini.nvim $(MINI_DIR); }
	git -C $(MINI_DIR) fetch -q origin
	git -C $(MINI_DIR) checkout -q "$$(nvim --clean --headless -l scripts/locked_rev.lua mini.nvim)"

# Isolated XDG tree for tests: plugins at their lockfile revisions, the config symlinked in. Needs the network.
install_pack:
	mkdir -p $(XDG_DIR)/config
	ln -sfn ../../../nvim $(XDG_DIR)/config/nvim
	nvim --clean --headless -l scripts/install_pack.lua

# Tests stay offline: they never install anything, so fail fast when the deps are missing or incomplete.
require_deps:
	@test -d $(MINI_DIR) && test -d $(XDG_DIR) || { echo "missing $(MINI_DIR) or $(XDG_DIR): run 'make install'" >&2; exit 1; }
	@nvim --clean --headless -l scripts/check_deps.lua

# What the last run's children left in the state dir (undo files from 'undofile', swap, shada, logs), so it doesn't
# grow run after run. nvim-pack.log, from install_pack, stays.
clean_state:
	@rm -rf $(XDG_DIR)/state/nvim/undo $(XDG_DIR)/state/nvim/swap $(XDG_DIR)/state/nvim/shada \
		$(XDG_DIR)/state/nvim/lsp.log $(XDG_DIR)/state/nvim/nvim.log

test: require_deps clean_state
	nvim --headless --noplugin -u ./scripts/test_init.lua -c "lua MiniTest.run()"

test_file: require_deps clean_state
	@test -n "$(FILE)" || { echo "usage: make test_file FILE=tests/test_foo.lua" >&2; exit 1; }
	nvim --headless --noplugin -u ./scripts/test_init.lua -c "lua MiniTest.run_file('$(FILE)')"

typecheck:
	VIMRUNTIME="$${VIMRUNTIME:-$$(nvim --clean --headless --cmd 'lua io.write(vim.env.VIMRUNTIME)' --cmd 'quit')}" lua-language-server --check "$(CURDIR)" --checklevel=Warning --configpath="$(CURDIR)/.luarc.json"
	@echo

lint:
	luacheck nvim scripts tests
	@echo

format:
	stylua --color always --respect-ignores --check .
	@echo

format_fix:
	stylua --color always --respect-ignores .
	@echo

check: format lint typecheck test

clean:
	rm -rf $(DEPS_DIR)