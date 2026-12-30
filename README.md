<!-- Don't delete it -->
<div name="readme-top"></div>

<!-- Organization Logo -->
<div align="center" style="display: flex; align-items: center; justify-content: center; gap: 16px;">
  <img alt="Stability Nexus" src="public/stability.svg" width="175">
  <img src="public/logo.svg" width="175" />
</div>

&nbsp;

<!-- Organization Name -->
<div align="center">

[![Static Badge](https://img.shields.io/badge/IdentityTokens_EVM-Contracts-228B22?style=for-the-badge&label=Stability%20Nexus&labelColor=FFC517)](https://identitytokens.stability.nexus/)

<!-- Correct deployed url to be added -->

</div>

<!-- Organization/Project Social Handles -->
<p align="center">
<!-- Telegram -->
<a href="https://t.me/StabilityNexus">
<img src="https://img.shields.io/badge/Telegram-black?style=flat&logo=telegram&logoColor=white&logoSize=auto&color=24A1DE" alt="Telegram Badge"/></a>
&nbsp;&nbsp;
<!-- X (formerly Twitter) -->
<a href="https://x.com/StabilityNexus">
<img src="https://img.shields.io/twitter/follow/StabilityNexus" alt="X (formerly Twitter) Badge"/></a>
&nbsp;&nbsp;
<!-- Discord -->
<a href="https://discord.gg/YzDKeEfWtS">
<img src="https://img.shields.io/discord/995968619034984528?style=flat&logo=discord&logoColor=white&logoSize=auto&label=Discord&labelColor=5865F2&color=57F287" alt="Discord Badge"/></a>
&nbsp;&nbsp;
<!-- Blogs -->
<a href="https://viewpoints.stability.nexus/">
  <img src="https://img.shields.io/badge/Stable_Viewpoints-Articles-2ea44f?style=flat&labelColor=facc15" alt="Stable Viewpoints"></a>
&nbsp;&nbsp;
<!-- LinkedIn -->
<a href="https://linkedin.com/company/stability-nexus">
  <img src="https://img.shields.io/badge/LinkedIn-black?style=flat&logo=LinkedIn&logoColor=white&logoSize=auto&color=0A66C2" alt="LinkedIn Badge"></a>
&nbsp;&nbsp;
<!-- Youtube -->
<a href="https://www.youtube.com/@StabilityNexus">
  <img src="https://img.shields.io/youtube/channel/subscribers/UCZOG4YhFQdlGaLugr_e5BKw?style=flat&logo=youtube&logoColor=white&logoSize=auto&labelColor=FF0000&color=FF0000" alt="Youtube Badge"></a>
</p>

---

<div align="center">
  <h1> IdentityTokens-EVM-Contracts</h1>
  <p>
    IdentityTokens-EVM-Contracts is a decentralized identity protocol built on EVM-compatible blockchains that enables individuals to self-issue ERC-721 NFT-based identity tokens with optional metadata such as name, social links, age, nationality, and residence. Users maintain full control over their digital identities and can attest other identity tokens on-chain, creating a transparent and verifiable web of trust. The system ensures efficient on-chain mappings between tokens, metadata, and attestation relationships, supporting multiple identity tokens per user while enabling scalable and reliable identity verification.
  </p>
</div>

---

## 🛠️ Tech Stack

### ⛓️ Blockchain (Smart Contracts)

- **Language:** Solidity ^0.8.24
- **Smart Contracts:** Custom EVM-based contracts implementing protocol logic, token standards, and access control
- **Development Framework:** Foundry
    - **Testing:** Forge Standard Library (`forge-std`)
    - **Deployment:** Forge Scripts (Anvil, Sepolia)
- **Libraries:**
    - OpenZeppelin Contracts v5.5.0
- **Static Analysis & Linting:**
    - Slither (security analysis)
    - Solhint (CI Solidity linting)
    - Foundry lint (additional Solidity linting)
    - Prettier Plugin Solidity (code formatting)

### 🌐 Frontend & Web3 Integration

- **Wagmi:** React hooks for Ethereum interactions (wallet connection, contract reads/writes, event tracking)
- **Ethers.js:** Ethereum library for interacting with providers and smart contracts
- **Wallet Integration:** MetaMask, WalletConnect (via Wagmi connectors)

### 🚀 CI/CD & DevOps

- **GitHub Actions:** Automated lint, build (Forge), and test workflows
- **Pre-commit Hooks:** Code quality enforcement before commits
- **Package Manager:** npm

---

## 📜 Deployed Smart Contracts (Sepolia Testnet)

The smart contracts are currently deployed on the Ethereum **Sepolia Testnet**:

| Smart Contract     | Contract Address                             | Sepolia Etherscan Link                                                                               |
| ------------------ | -------------------------------------------- | ---------------------------------------------------------------------------------------------------- |
| **IdentitySystem** | `0x8C1940e044B4e2f63E36B1c1312DdeE3Af9e5b8b` | [View on Etherscan](https://sepolia.etherscan.io/address/0x8C1940e044B4e2f63E36B1c1312DdeE3Af9e5b8b) |
| **ProfileSystem**  | `0xD09656B0E65dcf9Eb58d802c3A731Ae5008AE63F` | [View on Etherscan](https://sepolia.etherscan.io/address/0xD09656B0E65dcf9Eb58d802c3A731Ae5008AE63F) |

---

## 🔄 Workflow

To understand the development process, contribution flow, and project structure, please refer to the detailed workflow guide:

👉 [View Workflow](docs/WORKFLOWS.md)

---

## 🚀 Getting Started

### Prerequisites

To build, test, and deploy the smart contracts, ensure the following tools are installed:

- **Node.js (v18 or higher)** – Required for managing dependencies and running formatting/linting tools.
- **Foundry** – Primary development framework for compiling, testing, and deploying smart contracts.
- **Git** – Required for cloning the repository and managing submodules.
- **GNU Make** – Runs the development commands defined in the Makefile.
- **Web3 Wallet (e.g., MetaMask)** – For interacting with deployed contracts on local or live networks.

## Installation

### 1. Clone the Repository

Clone the project and navigate into the root directory:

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

#### Gas Snapshot Checks

CI checks deterministic test gas usage against the committed `.gas-snapshot`. Fuzz and invariant tests still run
in CI, but their generated sequences vary between runs, so the exact snapshot check excludes them. The committed
baseline was generated with Foundry v1.11.0; use that version when running this check locally:

```bash
make gas-check
```

The check fails on any difference, including gas decreases and tests missing from the baseline. When a change is intentional,
regenerate the baseline, review its diff, and commit it with the change:

```bash
FOUNDRY_PROFILE=ci forge snapshot --no-match-test '^(test_Fuzz|invariant_)'
git diff -- .gas-snapshot
```

### 4. Deploy Locally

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

### 5. Configure Testnet or Live Deployment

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

## We appreciate your feedback and contributions!

<p align="center">
  © 2026 The Stable Order.
</p>
