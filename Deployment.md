# Deployments

All deployments of contracts in this repo, including test/beta versions, are documented in this file.
This file lists the addresses of the contracts that have been deployed as well as the constructor parameters that have been used.

Only the `v0.0.7` deployment has a published git tag in this repository (`v0.0.7`). Earlier rows are kept as deployment history.


| Network | Network ID | Version | Contract `IdentitySystem.sol` Address | Contract `IdentitySystem.sol` Parameters | Contract `ProfileSystem.sol` Address | Contract `ProfileSystem.sol` Parameters | Comments |
|---|---|---|---|---|---|---|---|
| Sepolia (Testnet) | 11155111 | v0.0.1 | `0xe886929760A5B8E47Cb42679512C920Fd1b14431` | None | `0xDf36b4Cc1fB9d65CB371e0ee88EB9e4b4A30E423` | None | Initial Sepolia Testnet deployment |
| Sepolia (Testnet) | 11155111 | v0.0.2 | `0xB0E21B4901DD434A2e49C983529eB7094bf4D978` | None | `0xDc9058F434299c619Dc6f885F850ee133327DA4e` | `_identitySystem` | Renames `endorse` → `attest` (all selectors changed) and drops `age` from `ProfileMetadata`. Supersedes v0.0.1; state is not migrated. |
| Sepolia (Testnet) | 11155111 | v0.0.3 | `0x82b049805626202D04c7450b386732B34180D634` | None | `0x34bC039aD24cd2c13b093847612180FdbEAdC78a` | `_identitySystem` | Adds paged attestation queries and the detailed attester view. Supersedes v0.0.2; state is not migrated. |
| Sepolia (Testnet) | 11155111 | v0.0.4 | `0x4F9A3a0a3f1f6A46b4DC862F15923321b40E96C0` | None | `0x62Decd4cEDd40e4816418034b54A5396f487379C` | `_identitySystem` | Flattens `AttesterView` to carry the attester's `displayName` beside the `Attestation` struct, replacing `profileTokenId`. Supersedes v0.0.3; state is not migrated. |
| Sepolia (Testnet) | 11155111 | v0.0.5 | `0x7e4d3e0b03353Bc344e50FB315e3CAC56385F44C` | None | `0xf5252b758f777B44fDC247ab97388bF6B1c44A7D` | `_identitySystem` | Typed token ids (`id-`/`tk-`/`pf-` per-type serials with `tokenURI` labels) and editable profiles (`updateProfile`, avatar, 6 fixed custom-link slots). Supersedes v0.0.4; state is not migrated. |
| Sepolia (Testnet) | 11155111 | v0.0.6 | `0x15253A56CD3EbC2893914C2139094dc92a42c016` | None | `0x17dc6AA09432d61ca630b523DAF01fB2b98Bd58D` | `_identitySystem` | Unbounded custom links: `LinkUpdate` takes a `uint32 index` and `getLinks(tokenId, offset, limit)` is paginated. Supersedes v0.0.5; state is not migrated. |
| Sepolia (Testnet) | 11155111 | v0.0.7 | `0x8C1940e044B4e2f63E36B1c1312DdeE3Af9e5b8b` | `_dev`, `_devFeeReceiver`, `_devFee` | `0xD09656B0E65dcf9Eb58d802c3A731Ae5008AE63F` | `_identitySystem` | Optional dev-fee donation on user actions (`_dev` and `_devFeeReceiver` = AOSSIE `0xda4772b474C4490D482094e836Dcae1979e0d6d4`, `_devFee` = 100); flagging requires a 30-day-old root and counts only 30-day-old roots toward auto-flag; token creators can no longer attest their own tokens; profile transfers are two-step (`transferToken` offers, `acceptProfileTransfer` / `cancelProfileTransfer`). Supersedes v0.0.6; state is not migrated. |


---

## Deploying

Use the deployment steps in [README.md](README.md#4-deploy-locally) (local Anvil) and [README.md](README.md#5-configure-testnet-or-live-deployment) (testnet or live). The README keeps the full command order and safety notes in one place.

For verification, pass the explorer verification flags to `forge script` through `FLAGS` during deployment, or verify later with `forge verify-contract` using the deployed address and constructor arguments. Existing deployments (including Sepolia `v0.0.7`) should also be verified before relying on the explorer's Write Contract tab. To verify `v0.0.7`, check out its `v0.0.7` git tag and submodule commits (`git checkout v0.0.7 && git submodule update --init --recursive`) before running `forge verify-contract`, because `src/` and `foundry.toml` changed after that tag.

**Note to developers:** after making a new deployment, please:

1. create a git tag for the deployed version;
2. add a new row to the table above with the deployment addresses and constructor parameters;
3. for a Sepolia deployment, update the addresses in `README.md` too.