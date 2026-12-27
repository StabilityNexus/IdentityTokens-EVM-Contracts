.DEFAULT_GOAL := help

-include .env

# Make preserves quotes in included values; strip one optional pair for the shell.
RPC_URL_NORMALIZED := $(patsubst "%",%,$(strip $(RPC_URL)))

.PHONY: help setup install build test clean fmt fmt-check lint coverage deploy deploy-anvil

# Show the available development commands (the default target).
help:
	@echo "Commands:"
	@echo "  make setup        Install pinned project dependencies"
	@echo "  make install      Alias for setup"
	@echo "  make build        Compile contracts"
	@echo "  make test         Run tests"
	@echo "  make clean        Remove build artifacts"
	@echo "  make fmt          Format Solidity files with Prettier"
	@echo "  make fmt-check    Check Solidity formatting"
	@echo "  make lint         Run Foundry's Solidity linter"
	@echo "  make coverage     Generate a test coverage summary"
	@echo "  make deploy-anvil Deploy to a running local Anvil node"
	@echo "  make deploy       Deploy using RPC_URL and PRIVATE_KEY from .env"

# Restore recorded versions without upgrading dependencies.
setup:
	npm ci
	git submodule update --init --recursive

# Keep the existing installation command as a safe alias.
install: setup

# Compile contracts and generate artifacts using foundry.toml settings.
build:
	forge build

# Run the Foundry unit and integration test suite.
test:
	forge test

# Remove generated Foundry build artifacts and compiler caches.
clean:
	forge clean

# Apply the project Prettier formatting rules to Solidity files.
fmt:
	npm run sol-fmt-all

# Check Solidity formatting without modifying files.
fmt-check:
	npm run sol-check-all

# Use the installed Foundry toolchain; Solhint setup is tracked separately.
lint:
	forge lint

# Use minimal IR optimization to avoid stack-too-deep errors during coverage.
coverage:
	forge coverage --ir-minimum

# HelperConfig reads PRIVATE_KEY and optional dev settings from .env.
# FLAGS can supply network-specific options such as --legacy or --verify.
deploy:
	@test -n "$(RPC_URL_NORMALIZED)" || { echo "Set RPC_URL in .env or pass RPC_URL=... to make."; exit 1; }
	forge script script/Deploy.s.sol:Deploy --rpc-url "$(RPC_URL_NORMALIZED)" --broadcast $(FLAGS)

# HelperConfig supplies the public Anvil test key on chain 31337.
deploy-anvil:
	forge script script/Deploy.s.sol:Deploy --rpc-url http://127.0.0.1:8545 --broadcast
