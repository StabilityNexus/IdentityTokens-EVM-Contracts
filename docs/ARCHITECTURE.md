# Architecture

This is a short map of how the contracts in this repo fit together. For the full behavior, follow the source files linked below.

```mermaid
flowchart LR
  IdentitySystem["IdentitySystem<br/>ERC-721"]
  DevFeeModule["DevFeeModule"]
  AttestationModule["AttestationModule"]
  FlagModule["FlagModule"]
  ProfileSystem["ProfileSystem"]

  IdentitySystem -->|inherits| DevFeeModule
  IdentitySystem -->|inherits| AttestationModule
  IdentitySystem -->|inherits| FlagModule
  ProfileSystem -->|mintProfileToken| IdentitySystem
  IdentitySystem -->|cleanupBurnedProfile on burn| ProfileSystem
```

## Contract layout

- [`src/IdentitySystem.sol`](../src/IdentitySystem.sol) is the main ERC-721 contract. It inherits [`DevFeeModule`](../src/modules/DevFeeModule.sol), [`AttestationModule`](../src/modules/AttestationModule.sol), and [`FlagModule`](../src/modules/FlagModule.sol). It creates root and sub tokens, mints profile tokens when `ProfileSystem` asks it to, keeps wallet and root token indexes, and builds `tokenURI`.
- [`src/ProfileSystem.sol`](../src/ProfileSystem.sol) owns profile metadata. Users call `createProfile` and `updateProfile` here directly. It validates and reserves usernames, stores profile fields, calls `IdentitySystem.mintProfileToken` during profile creation, updates editable fields and links, and releases the username when a profile is burned.
- [`src/modules/DevFeeModule.sol`](../src/modules/DevFeeModule.sol) holds the optional donation settings (`dev`, `devFee`, `devFeeReceiver`) and the two step dev handover.
- [`src/modules/AttestationModule.sol`](../src/modules/AttestationModule.sol) stores time bound attestations, clamps them to token expiry, and handles revocation.
- [`src/modules/FlagModule.sol`](../src/modules/FlagModule.sol) handles manual flags by eligible roots and auto flagging after revocation thresholds are reached.
- [`src/libraries/DataTypes.sol`](../src/libraries/DataTypes.sol), [`src/libraries/Errors.sol`](../src/libraries/Errors.sol), and [`src/libraries/Events.sol`](../src/libraries/Events.sol) keep shared structs, custom errors, and events in one place.

## Token types and IDs

`DataTypes.TokenType` defines three token types: `ROOT`, `SUB`, and `PROFILE`.

`IdentitySystem` keeps a separate counter per type (`minted[TokenType]`). A new id is built like this:

```solidity
uint256 serial = ++minted[uint256(t)];
return (uint256(t) + 1) * SERIAL_SPACE + ((serial * MIX + uint256(t) * SALT) % SERIAL_SPACE);
```

The first digit block encodes the type (`type + 1`), and the remaining 10 digits are a mixed serial. `tokenTypeOf(id)` decodes the type from the id, and `formatTokenId(id)` renders the user facing form (`id-...`, `tk-...`, `pf-...`).

Root tokens are soulbound. Profile tokens move in two steps: the holder offers the transfer with `transferToken`, the recipient accepts with `acceptProfileTransfer`, and the holder can cancel with `cancelProfileTransfer` before acceptance.

## Profile data

`ProfileSystem` stores profile metadata in `profiles[tokenId]` and keeps lookups such as `usernameTaken`, `usernameToProfileTokenId`, and `hasMintedProfile`. A profile needs a valid, unique username (3 to 32 chars, `a-z`, `0-9`, `.`, `_`). The username is permanent; other profile fields can be updated through `updateProfile`, and custom links are read in pages with `getLinks`.

When a profile is burned, IdentitySystem clears the token ownership/index data and ProfileSystem clears the profile record and username mappings. The username can be registered again later. `hasMintedProfile` is set when a wallet creates a profile and stays true, so the wallet that created a profile cannot create another one. A wallet that only received a profile by transfer and then burned it can still create its first profile if it never created one before.

## Storage layout notes

IdentitySystem keeps the main on chain indexes:

- `ownerToRootId` maps a wallet address to its root token id, and `rootIdentities` maps that root token id to the `RootIdentity` record (so the lookup goes wallet -> root id -> root record).
- `tokens` stores token records by token id.
- `walletTokens` and `rootToTokenIds` store token id lists per wallet and per root.
- `_walletTokenIndex` and `_rootTokenIndex` store the array position for each token id, so removals use swap and pop in O(1) instead of shifting the whole array.
- `hasProfile` tracks whether a wallet currently holds a profile; `getProfileTokenId(wallet)` scans that wallet's `walletTokens` list to find the current profile token.

Flag state and lifetime attestation counters (`isFlagged`, `flagCount`, `totalAttestationCount`, `revokedCount`) are stored on the token record in `IdentitySystem` (`tokens[tokenId]`) and are removed when the token is burned. `totalAttestationCount` only counts eligible roots for auto-flag logic, not every attestation. The active attestation count is not stored on the token record; `getActiveAttestationCount` calculates it from the attestation records kept by `AttestationModule`. Those attestation records and the module's flagged/counted tracking remain after a burn.

## Facts and trust

The contracts record facts, and each app decides who to trust.

## Upgrades

Nothing is upgradeable. There is no proxy or upgrade hook. Each version is deployed fresh at a new address, so identities, profiles, and attestations start empty. The dev fee settings (`dev`, `devFeeReceiver`, `devFee`) are initialized from constructor arguments on each deployment, with `devFee` defaulting to 100 in the deploy script.
