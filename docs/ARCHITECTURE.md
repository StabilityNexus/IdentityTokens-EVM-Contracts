# Architecture

This page explains how the contracts work and why the main rules exist. For full behavior, follow the source files linked below.

## Contract map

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

`IdentitySystem` is the main ERC-721 contract. It owns token state and implements the hooks that the modules need. `ProfileSystem` owns profile metadata and is the contract users call for profile creation and edits.

## Main flows

### Attest, revoke, and auto flag

```mermaid
flowchart TD
  A["attestToken(tokenId, duration)"] --> B{"Checks pass?"}
  B -->|No| X["Revert: no root / not active token / self attestation / already active / token expires too soon"]
  B -->|Yes| C["Store attestation<br/>set active index<br/>emit AttestationGiven"]
  C --> D{"Attester root is 30+ days old<br/>and not counted before?"}
  D -->|Yes| E["totalAttestationCount +1"]
  D -->|No| F["No count change"]
  E --> G["Attestation stays active until expiry or revoke"]
  F --> G
  G --> H["revokeAttestation(tokenId)"]
  H --> I{"Checks pass?"}
  I -->|No| Y["Revert: no root / token missing / no active attestation / not yours / already revoked / expired"]
  I -->|Yes| J["Set revokedAt<br/>clear active flag<br/>emit AttestationRevoked"]
  J --> K{"Was this attester counted<br/>and not already counted as revoked?"}
  K -->|Yes| L["revokedCount +1"]
  K -->|No| M["No count change"]
  L --> N{"totalAttestationCount >= 20<br/>and auto flag not set<br/>and revokedCount * 3 >= totalAttestationCount?"}
  M --> N
  N -->|Yes| O["flagCount +1<br/>isFlagged = true<br/>emit TokenAutoFlagged"]
  N -->|No| P["No auto flag"]
```

Important details from the code:
- `attestToken` rejects if the caller has no root, the token is not active, the caller is the token owner or creator, there is already an active attestation, or the clamped expiry is not in the future (`AttestationModule.attestToken`).
- A root younger than 30 days can still attest, but that attestation is not counted for auto flag (`_attesterCounted` is set only when `_isEstablishedRoot` is true).
- `revokeAttestation` rejects missing token, missing active attestation, wrong attester, already revoked, or expired attestation. It also does not let a revoked/expired attestation be revoked again.
- Auto flag runs only during `revokeAttestation`. It triggers once when total counted attestations are at least 20 and revoked counted attestations are at least one third.

### Two step profile transfer

Holder actions:

```mermaid
flowchart TD
  A["Holder calls transferToken(profileId, to)"] --> B{"Checks pass?"}
  B -->|No| X["Revert: not holder / root transfer / self transfer / zero address / recipient has no root / recipient already has profile"]
  B -->|Yes| C["Store pendingProfileTransfer<br/>emit ProfileTransferOffered"]
  C --> D{"What does the holder do next?"}
  D -->|"cancelProfileTransfer(profileId)"| E{"Checks pass?"}
  E -->|No| Y["Revert: not holder / no pending transfer"]
  E -->|Yes| F["Clear pending transfer<br/>emit ProfileTransferCancelled"]
  D -->|"transferToken(profileId, someoneElse)"| G["Cancel old offer<br/>store new recipient<br/>emit cancelled + offered"]
  D -->|"Nothing"| H["Offer stays pending for the recipient"]
```

Recipient action:

```mermaid
flowchart TD
  A["Recipient calls acceptProfileTransfer(profileId)"] --> B{"Checks pass?"}
  B -->|No| X["Revert: no pending transfer / wrong recipient / recipient already has profile"]
  B -->|Yes| C["Clear pending transfer<br/>move hasProfile flag<br/>move token with _moveToken<br/>emit TokenTransferred"]
```

Profile transfers are not a normal ERC-721 transfer. `transferToken` only creates an offer for profile tokens. Only the named recipient can accept it with `acceptProfileTransfer`. Only the holder can cancel with `cancelProfileTransfer` or offer the profile to someone else. `acceptProfileTransfer` checks the recipient again, because the recipient may have received another profile after the offer was made.

## Why the main rules exist

| Rule | Why it exists | Test that proves it |
| --- | --- | --- |
| Root tokens cannot be transferred | A root is the anchor identity for a wallet (`ownerToRootId` points to it and modules use it as caller identity). Moving it would break that link. | `test_RevertIf_TransferToken_Root` (`test/unit/Token.t.sol`) |
| A token cannot be attested by its owner or creator | This blocks self vouching, including parking a token in another wallet and attesting it. | `test_RevertIf_AttestToken_SelfAttestation`, `test_RevertIf_AttestToken_CreatorWhileParked` (`test/unit/Attestation.t.sol`) |
| A root younger than 30 days cannot flag and does not count toward auto flag | Fresh wallets should not be able to create fast fake signal. A new root can still attest, but only established roots affect the auto flag counters. | `test_RevertIf_FlagToken_RootTooNew`, `test_AutoFlag_IgnoresFreshRoots`, `test_AutoFlag_FreshRootDoesNotCount` (`test/unit/Flag.t.sol`) |
| Auto flag needs at least 20 counted attestations and at least one third revoked | The threshold avoids a tiny number of revokes flipping a token. It only runs when there is enough counted history. | `test_AutoFlag_WhenThresholdExceeded`, `test_AutoFlag_SkippedBelowMinAttestations`, `test_Fuzz_AutoFlag_ThresholdAndOneTime` (`test/unit/Flag.t.sol`) |
| Profile transfer is two step | The recipient must opt in, so a wallet cannot be forced to receive a profile. | `test_TransferToken_ProfileOnlyOffers`, `test_AcceptProfileTransfer`, `test_RevertIf_TransferToken_ProfileRecipientHasNoRoot`, `test_RevertIf_AcceptProfileTransfer_NotRecipient` (`test/unit/ProfileTransfer.t.sol`) |

## Token types and IDs

`DataTypes.TokenType` defines `ROOT`, `SUB`, and `PROFILE`. `IdentitySystem` keeps a separate counter per type and builds ids like this:

```solidity
uint256 serial = ++minted[uint256(t)];
return (uint256(t) + 1) * SERIAL_SPACE + ((serial * MIX + uint256(t) * SALT) % SERIAL_SPACE);
```

The first digit block encodes the type and the last 10 digits are a mixed serial. `tokenTypeOf(id)` decodes the type and `formatTokenId(id)` renders the UI form (`id-...`, `tk-...`, `pf-...`).

## Profile data

`ProfileSystem` stores profile metadata in `profiles[tokenId]` and keeps lookups such as `usernameTaken`, `usernameToProfileTokenId`, and `hasMintedProfile`. A profile needs a valid, unique username (3 to 32 chars, `a-z`, `0-9`, `.`, `_`). The username is permanent. Other fields can change through `updateProfile`, and custom links are read in pages with `getLinks`.

When a profile is burned, IdentitySystem clears ownership and index data and ProfileSystem clears the profile record and username mappings. The username can be registered again later. `hasMintedProfile` stays true for the wallet that created the profile, so that wallet cannot create another one. A wallet that only received a profile by transfer and then burned it can still create its first profile if it never created one before.

## Storage notes

The storage fields are mostly direct mappings from code. The part that is easy to miss is token list removal.

`walletTokens` and `rootToTokenIds` are arrays because the contract needs to list tokens by wallet and by root. When a token is removed, `_removeFromWalletList` and `_removeFromRootTokenList` swap the last item into the removed slot, update that moved token's index, then pop the last item. This keeps removal O(1) and avoids shifting the whole array. The extra index mappings (`_walletTokenIndex`, `_rootTokenIndex`) exist only to make that swap-and-pop possible.

Attestation and flag state is split on purpose. `IdentitySystem.tokens[tokenId]` stores token facts such as `isFlagged`, `flagCount`, `totalAttestationCount`, and `revokedCount`. `AttestationModule` stores the attestation records and the lookup maps used to answer "has this root attested this token" and "which tokens did this root attest". `getActiveAttestationCount` is calculated from those records, not stored on the token.

## Limits and abuse

The contracts record on-chain facts, but they cannot prove a real person is unique.

For example, one person can control 20 wallets, create one root on each, wait 30 days, have each root attest a target token, then revoke those attestations. If those are the first 20 counted attestations on that token, 7 of the 20 revokes are enough to trigger the auto flag (`7 * 3 >= 20`, while `6 * 3 < 20`). The flag appears on the 7th revoke, and `FlagModule._checkFlaggingThresholdInternal` sets `isFlagged` to true and increases `flagCount` by 1. The executed Foundry test for this scenario is `test_20AgedRootsFromOneControllerAutoFlagOnSeventhRevoke` in `test/unit/AutoFlagAbuse.t.sol`.

This is not undone by the contract. There is no unflag or unrevoke function. The counted totals and revoked totals stay on the token record, so further revokes cannot clear the flag or add a second auto flag. The token owner can burn the token, which deletes the token record (including `isFlagged` and the counts) and ownership data, but the attestation records remain. Burning does not create a positive trust signal and does not erase the fact that the flag happened while the token existed.

## Facts and trust

The contracts record facts, and each app decides who to trust.

An app can safely read facts such as: this wallet has a root, this token exists, this profile username points to this token, this token has active attestations, this token was flagged, or this address is the current owner. An app must decide what those facts mean.

Example: an app that wants "one person, one account" could require a wallet with a root, a profile token, no flag, and at least 3 active attestations from roots older than 30 days that the app already trusts. Another app could use a different rule. The contracts give the facts; the app chooses the policy.

## Upgrades

Nothing is upgradeable. There is no proxy or upgrade hook. Each version is deployed fresh at a new address, so identities, profiles, and attestations start empty. The dev fee settings (`dev`, `devFeeReceiver`, `devFee`) are initialized from constructor arguments on each deployment, with `devFee` defaulting to 100 in the deploy script.
