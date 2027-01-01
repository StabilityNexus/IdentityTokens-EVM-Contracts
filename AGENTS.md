# Agent guide

This is one Foundry project. Start with the [architecture guide](docs/ARCHITECTURE.md), [setup guide](SETUP.md), relevant source and tests, and [contribution guide](CONTRIBUTING.md).

## Setup and checks

- Follow [SETUP.md](SETUP.md) for prerequisites, pinned dependencies, local testing, and deployment. Do not use `forge install` for setup.
- Use `make test` for the suite, `make fmt-check` for Prettier, and `make lint` for Solhint and Foundry lint. Prettier is the Solidity formatter; do not run `forge fmt` on this repo.
- `make gas-check` compares deterministic tests with `.gas-snapshot` using the CI profile. It excludes `test_Fuzz` and `invariant_` tests; use Foundry v1.11.0 for an exact local comparison. [Update the snapshot](README.md#gas-snapshot-checks) when gas changes intentionally.
- Unit and invariant tests share [`BaseTest`](test/utils/BaseTest.sol) for contract setup and root, token, profile, and aged-attester helpers. Reuse it and call `super.setUp()` when overriding setup.
- For new tests, use [test-gap-check](.agents/skills/test-gap-check/SKILL.md) to compare existing coverage and show a regression the new test would catch.

## Contract behavior to preserve

- `IdentitySystem` owns ERC-721 tokens. Root identities cannot transfer or burn. Sub-tokens transfer through `transferToken`; profile tokens move only after an offer through `transferToken` and acceptance through `acceptProfileTransfer`. Raw ERC-721 transfers are blocked.
- A profile recipient needs a root identity and cannot already hold a profile. `ProfileSystem.hasMintedProfile` permanently prevents a wallet from minting a second profile, even after transfer or burn.
- Profile usernames must be unique, 3–32 bytes, and use only lowercase `a-z`, digits, `.` or `_`. They cannot be edited; burning the profile releases the username. Custom links can be appended across calls; gas limits how many fit in one call, not the total.
- Attestation duration has no three-year cap. `attestToken` clamps expiry to the token's expiry when set. An attester cannot attest a token they created or currently hold.
- Manual flagging requires a root at least 30 days old. Auto-flagging uses distinct attesters whose roots were established when they attested: at least 20 counted attesters and at least one-third counted revokers. Manual and automatic flags both increment `flagCount`; only automatic flagging sets `isFlagged`.
- `getWalletTokens` follows the current holder; `getTokensForRoot` follows the root that created the token, even after transfer. Both indexes must drop a burned token.
- `formatTokenId` has a matching implementation in the separate [frontend repository's `lib/tokenId.ts`](https://github.com/StabilityNexus/IdentityTokens-EVM-Frontend/blob/main/lib/tokenId.ts); check both sides when changing token ID formatting.
- Contracts are not upgradeable; changed behavior requires a new deployment. Avoid Cancun opcodes in deployed code for Ethereum Classic; see [`EvmCompat.t.sol`](test/integration/EvmCompat.t.sol).
- A changed function, event, or error needs a matching update in the frontend's [`lib/contracts.ts`](https://github.com/StabilityNexus/IdentityTokens-EVM-Frontend/blob/main/lib/contracts.ts); changed errors also need [`lib/errors.ts`](https://github.com/StabilityNexus/IdentityTokens-EVM-Frontend/blob/main/lib/errors.ts).
- Keep shared types, errors, and events in `src/libraries/`. Do not edit generated output or vendored dependencies.

## Contributions

- Follow the issue assignment and discussion process in [CONTRIBUTING.md](CONTRIBUTING.md). Discuss changes that affect contributor workflows on the issue before coding.
- Keep PRs focused and linked to an issue. Describe validation and any ABI, storage, gas, security, deployment, or frontend impact; say when an area is unaffected.
- Self-review the complete diff, then use [fresh-diff-review](.agents/skills/fresh-diff-review/SKILL.md) in a separate session or with a reviewer that did not write the change before requesting maintainer review.
