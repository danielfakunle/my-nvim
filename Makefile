DEPS_DIR := deps
MINI_DIR := $(DEPS_DIR)/mini.nvim
XDG_DIR := $(DEPS_DIR)/xdg

.PHONY: install install_pack require_deps clean test test_file lint typecheck check format format_fix

$(MINI_DIR):
	mkdir -p $(DEPS_DIR)
	git clone --filter=blob:none https://github.com/nvim-mini/mini.nvim $(MINI_DIR)

install: $(MINI_DIR) install_pack

# Isolated XDG tree for tests: plugins at their lockfile revisions, the config symlinked in. Needs the network.
install_pack:
	mkdir -p $(XDG_DIR)/config
	ln -sfn ../../../nvim $(XDG_DIR)/config/nvim
	nvim --clean --headless -l scripts/install_pack.lua

# Tests stay offline: they never install anything, so fail fast when the deps are missing.
require_deps:
	@test -d $(MINI_DIR) -a -d $(XDG_DIR) || { echo "missing $(MINI_DIR) or $(XDG_DIR): run 'make install'" >&2; exit 1; }

test: require_deps
	nvim --headless --noplugin -u ./scripts/minimal_init.lua -c "lua MiniTest.run()"

test_file: require_deps
	nvim --headless --noplugin -u ./scripts/minimal_init.lua -c "lua MiniTest.run_file('$(FILE)')"

typecheck:
	VIMRUNTIME="$${VIMRUNTIME:-$$(nvim --clean --headless --cmd 'lua io.write(vim.env.VIMRUNTIME)' --cmd 'quit')}" lua-language-server --check "$(PWD)/nvim" --checklevel=Warning --configpath="$(PWD)/.luarc.json"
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