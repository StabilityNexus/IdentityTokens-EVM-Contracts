.DEFAULT_GOAL := help

-include .env

.PHONY: help setup env install build test e2e clean fmt fmt-check lint coverage gas-check deploy deploy-anvil

help:
	@echo "Commands:"
	@echo "  make setup        Install pinned project dependencies"
	@echo "  make env          Create .env from .env.example if absent"
	@echo "  make install      Alias for setup"
	@echo "  make build        Compile contracts"
	@echo "  make test         Run tests"
	@echo "  make e2e          Run the end-to-end test on a local Anvil node"
	@echo "  make clean        Remove build artifacts"
	@echo "  make fmt          Format Solidity files with Prettier"
	@echo "  make fmt-check    Check Solidity formatting"
	@echo "  make lint         Run Solhint and Foundry lint"
	@echo "  make coverage     Generate a test coverage summary"
	@echo "  make gas-check    Check the committed gas snapshot"
	@echo "  make deploy-anvil Deploy to a running local Anvil node"
	@echo "  make deploy       Deploy using RPC_URL and PRIVATE_KEY from .env"

# Restore recorded versions without upgrading dependencies.
setup:
	@command -v forge >/dev/null 2>&1 || { echo "Foundry is required. Install it from https://getfoundry.sh/ before make setup."; exit 1; }
	npm ci
	git submodule update --init --recursive

# Copy only when absent so local credentials are preserved.
env:
	@test -r .env.example || { echo "Cannot read .env.example" >&2; exit 1; }
	@umask 077; tmp=$$(mktemp .env.tmp.XXXXXX) || exit 1; \
	if ! cat .env.example > "$$tmp"; then rm -f "$$tmp"; echo "Could not copy .env.example" >&2; exit 1; fi; \
	if ln "$$tmp" .env 2>/dev/null; then rm -f "$$tmp"; echo "Created .env from .env.example"; \
	elif [ -e .env ]; then rm -f "$$tmp"; echo ".env already exists"; \
	else rm -f "$$tmp"; echo "Could not create .env" >&2; exit 1; fi

install: setup

build:
	forge build

test:
	forge test

# Starts and stops its own Anvil node on port 8545.
e2e:
	bash test/e2e/run.sh

clean:
	forge clean

fmt:
	npm run sol-fmt-all

fmt-check:
	npm run sol-check-all

lint:
	npm run sol-lint
	forge lint

# Use minimal IR optimization to avoid stack-too-deep errors during coverage.
coverage:
	forge coverage --ir-minimum

# Snapshot deterministic tests; generated-input and stateful runs vary.
gas-check:
	forge --version
	FOUNDRY_PROFILE=ci forge snapshot --no-match-test '^(test_Fuzz|invariant_)' --check

# HelperConfig reads PRIVATE_KEY and optional dev settings from .env.
# Make preserves quotes in included values; export normalized credentials only for deploy.
# FLAGS can supply network-specific options such as --legacy or --verify.
deploy: export RPC_URL_NORMALIZED := $(patsubst "%",%,$(strip $(RPC_URL)))
deploy: export PRIVATE_KEY := $(patsubst "%",%,$(strip $(PRIVATE_KEY)))
deploy:
	@test -n "$$RPC_URL_NORMALIZED" || { echo "Set RPC_URL in .env or pass RPC_URL=... to make."; exit 1; }
	@test -n "$$PRIVATE_KEY" || { echo "Set PRIVATE_KEY in .env or pass PRIVATE_KEY=... to make."; exit 1; }
	forge script script/Deploy.s.sol:Deploy --rpc-url "$$RPC_URL_NORMALIZED" --broadcast $(FLAGS)

# HelperConfig supplies the public Anvil test key on chain 31337.
deploy-anvil:
	forge script script/Deploy.s.sol:Deploy --rpc-url http://127.0.0.1:8545 --broadcast
