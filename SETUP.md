# Setup

## Prerequisites and installation

### Prerequisites

To build, test, and deploy the smart contracts, ensure the following tools are installed:

- **Node.js (v18 or higher)** – Required for managing dependencies and running formatting/linting tools.
- **Foundry** – Primary development framework for compiling, testing, and deploying smart contracts.
- **Git** – Required for cloning the repository and managing submodules.
- **GNU Make** – Runs the development commands defined in the Makefile.
- **Web3 Wallet (e.g., MetaMask)** – For interacting with deployed contracts on local or live networks.

## Installation

### 1. Clone the Repository

Contributors should fork first and add the `upstream` remote as described in [CONTRIBUTING.md](CONTRIBUTING.md). For a read-only local checkout, clone the project and navigate into the root directory:

```bash
git clone https://github.com/StabilityNexus/IdentityTokens-EVM-Contracts.git
cd IdentityTokens-EVM-Contracts
```

### 2. Install Dependencies

Install Foundry if it is not already available:

```bash
curl -L https://foundry.paradigm.xyz | bash
foundryup
```

Open a new terminal if needed so `forge`, `cast`, and `anvil` are on your PATH. Then run:

```bash
make setup
```

This runs `npm ci` to install the versions in `package-lock.json`, followed by
`git submodule update --init --recursive` to restore OpenZeppelin and Forge Std at the commits recorded by the repository.
Setup does not upgrade dependencies.

### 3. Build and Test

```bash
make build
make test
```

Foundry uses Solidity 0.8.24 as configured in `foundry.toml` and downloads the compiler if needed.
Tests run in Foundry's temporary EVM; they do not require Anvil or a wallet.
You can also run the suite with `npm test` and forward Foundry options:

```bash
npm test -- --match-contract RootIdentityTest
```

Run the generated-input tests on their own with `forge test --match-test test_Fuzz`. For the CI run count (1,000
inputs per fuzz test), use `FOUNDRY_PROFILE=ci forge test --match-test test_Fuzz`.

Run the stateful invariant tests with `forge test --match-path 'test/invariant/*.t.sol'`. They exercise token
indexing through transfers and burns, and attestation counts using roots older than 30 days. The handlers use
valid actions only; any unexpected revert fails the run. On failure, Foundry prints the call sequence. Rerun the
focused test with `--fuzz-seed <reported-seed> -vvvv` to inspect the failure trace.

Run `make` or `make help` to list the available commands:

| Command          | Purpose                                                      |
| ---------------- | ------------------------------------------------------------ |
| `make e2e`       | Run the end-to-end test on a local Anvil node (needs `jq`)   |
| `make fmt`       | Format Solidity files with Prettier                          |
| `make fmt-check` | Check Solidity formatting without changing files             |
| `make lint`      | Run Solhint (CI gate) and Foundry lint                       |
| `make coverage`  | Run tests and print a coverage summary                       |
| `make gas-check` | Check the committed gas snapshot with the CI profile         |
| `make env`       | Copy `.env.example` to `.env` when absent                    |
| `make clean`     | Remove generated Foundry build artifacts and compiler caches |

For additional build and test reports:

```bash
forge build --sizes
forge test --gas-report
forge test -vvvv
```

## Deploy locally

Start Anvil in one terminal:

```bash
anvil --host 127.0.0.1 --chain-id 31337
```

In a second terminal, from the repository root:

```bash
make deploy-anvil
```

The deployment script uses Anvil's public test accounts and prints the deployed contract addresses.
No `.env` file is needed for local development. These accounts are for local testing only.
Restarting Anvil without saved state resets the local chain; deploy again afterward.

## Configure testnet or live deployment

Copy the environment template:

```bash
make env
```

Set `RPC_URL` to the target network's RPC endpoint and `PRIVATE_KEY` to the deployment account's key.
Keep `.env` private; it is ignored by Git. The optional `DEV` and `DEV_FEE_RECEIVER` settings default to the
AOSSIE wallet. `DEV_FEE` defaults to 100 (a suggested donation equal to the transaction gas fee), with a maximum of 5000.
Leave optional settings commented out to keep their defaults.

After checking the target network and deployment account, deploy with:

```bash
make deploy
```

This broadcasts transactions to the configured network. Extra Foundry options can be supplied through `FLAGS`,
for example `make deploy FLAGS="--legacy"` for a network that requires legacy transactions.
