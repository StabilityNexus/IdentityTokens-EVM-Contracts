// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.24;

import { ERC721 } from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import { Base64 } from "@openzeppelin/contracts/utils/Base64.sol";
import { AttestationModule } from "./modules/AttestationModule.sol";
import { DevFeeModule } from "./modules/DevFeeModule.sol";
import { FlagModule } from "./modules/FlagModule.sol";
import { DataTypes } from "./libraries/DataTypes.sol";
import { Errors } from "./libraries/Errors.sol";
import { Events } from "./libraries/Events.sol";

interface IProfileSystem {
    function cleanupBurnedProfile(uint256 tokenId) external;
    function sweepDevFees(address to) external;
}

/**
 * @title IdentitySystem
 * @notice Decentralised identity with soulbound roots, transferable
 *         tokens, time-based attestations, revocation and flagging.
 *         Inheritance chain:
 *           ERC721 → DevFeeModule → AttestationModule → FlagModule
 *         All abstract hooks from every module are resolved here.
 */
contract IdentitySystem is ERC721, DevFeeModule, AttestationModule, FlagModule {
    // id = (type + 1) * SERIAL_SPACE + 10 scrambled digits, shown as id-/tk-/pf- + the digits
    uint256 internal constant SERIAL_SPACE = 1e10;
    uint256 private constant MIX = 6_180_339_887; // coprime with 1e10, so serial -> digits is one-to-one
    uint256 private constant SALT = 3_141_592_653; // keeps the first id-/tk-/pf- from sharing digits

    // Per-type mint counters, indexed by TokenType
    uint256[3] public minted;

    // Admin & linked contracts
    address public immutable admin;
    address public profileSystem;

    // Profile ownership tracking (one profile per wallet, persistent mint guard lives in ProfileSystem)
    mapping(address => bool) public hasProfile;

    // Profile token id => wallet it is offered to; the token moves only when that wallet accepts
    mapping(uint256 => address) public pendingProfileTransfer;

    // Root identity storage
    mapping(uint256 => DataTypes.RootIdentity) public rootIdentities;
    mapping(address => uint256) public ownerToRootId;

    // Token storage
    mapping(uint256 => DataTypes.Token) public tokens;
    mapping(uint256 => uint256[]) public rootToTokenIds;

    // Transfer history per token
    mapping(uint256 => address[]) public transferHistory;

    // Wallet-level token index
    mapping(address => uint256[]) public walletTokens;

    // O(1) index tracking for swap-and-pop removal
    mapping(address => mapping(uint256 => uint256)) private _walletTokenIndex;
    mapping(uint256 => mapping(uint256 => uint256)) private _rootTokenIndex;

    // Transfer control flags — prevent raw ERC721 transfers
    bool private _internalTransferActive;

    constructor(
        address _dev,
        address _devFeeReceiver,
        uint256 _devFee
    ) ERC721("Decentralized-Identity-Tokens", "DIT") DevFeeModule(_dev, _devFeeReceiver, _devFee) {
        admin = msg.sender;
    }

    // Admin

    modifier onlyAdmin() {
        if (msg.sender != admin) revert Errors.NotAdmin();
        _;
    }

    /**
     * @notice Links the ProfileSystem contract. Only the admin can do this, and only once.
     * @param _profileSystem Address of the ProfileSystem contract.
     */
    function setProfileSystem(address _profileSystem) external onlyAdmin {
        if (_profileSystem == address(0)) revert Errors.ZeroAddress();
        if (profileSystem != address(0)) revert Errors.ProfileSystemAlreadySet();
        profileSystem = _profileSystem;
        emit Events.ProfileSystemSet(_profileSystem);
    }

    /**
     * @notice Sends all donations held here and in ProfileSystem to devFeeReceiver. Only the dev can call this.
     */
    function withdrawDevFees() external onlyDev {
        uint256 own = address(this).balance;
        uint256 profileShare = profileSystem == address(0) ? 0 : profileSystem.balance;
        emit Events.DevFeesWithdrawn(devFeeReceiver, own + profileShare);

        if (profileShare != 0) IProfileSystem(profileSystem).sweepDevFees(devFeeReceiver);
        (bool ok, ) = devFeeReceiver.call{ value: own }("");
        if (!ok) revert Errors.DevFeeTransferFailed();
    }

    // Root Identity

    /**
     * @notice Creates your root identity. Each wallet can have only one, and it can't be transferred.
     * @param displayName The name shown for your identity.
     * @return The id of your new root identity.
     */
    function createRootIdentity(string calldata displayName) external payable returns (uint256) {
        if (ownerToRootId[msg.sender] != 0) revert Errors.AlreadyHasRoot();

        uint256 rootId = _nextId(DataTypes.TokenType.ROOT);
        _mint(msg.sender, rootId);

        ownerToRootId[msg.sender] = rootId;

        rootIdentities[rootId] = DataTypes.RootIdentity({
            walletAddress: msg.sender,
            displayName: displayName,
            tokenId: rootId,
            createdAt: block.timestamp,
            isActive: true
        });

        emit Events.RootIdentityCreated(rootId, msg.sender, displayName);
        return rootId;
    }

    // Profile Token Minting (called by ProfileSystem)

    /**
     * @notice Mints a profile token for a wallet. Only ProfileSystem can call this.
     * @param to The wallet getting the token. It needs an active root identity and no current profile.
     * @return The id of the new profile token.
     */
    function mintProfileToken(address to) external returns (uint256) {
        if (msg.sender != profileSystem) revert Errors.OnlyProfileSystem();
        if (hasProfile[to]) revert Errors.RecipientAlreadyHasProfile();

        uint256 rootId = ownerToRootId[to];
        if (rootId == 0) revert Errors.NoRootIdentity();
        if (!rootIdentities[rootId].isActive) revert Errors.RootDeactivated();

        uint256 tokenId = _nextId(DataTypes.TokenType.PROFILE);
        _mint(to, tokenId);

        // Initialize a Token struct so attestation/flagging hooks work seamlessly
        tokens[tokenId] = DataTypes.Token({
            tokenId: tokenId,
            parentRootId: rootId,
            tokenName: "Profile",
            tokenType: "PROFILE",
            tokenValue: "",
            about: "",
            validUntil: 0,
            createdAt: block.timestamp,
            totalAttestationCount: 0,
            revokedCount: 0,
            isFlagged: false,
            flagCount: 0,
            transferCount: 0
        });

        _walletTokenIndex[to][tokenId] = walletTokens[to].length;
        walletTokens[to].push(tokenId);
        _rootTokenIndex[rootId][tokenId] = rootToTokenIds[rootId].length;
        rootToTokenIds[rootId].push(tokenId);
        transferHistory[tokenId].push(to);

        hasProfile[to] = true;

        emit Events.TokenCreated(tokenId, rootId, "Profile", "PROFILE");
        return tokenId;
    }

    // Token

    /**
     * @notice Creates a transferable token under your root identity. You need an active root identity first.
     * @param tokenName Name of the token, like "GitHub".
     * @param tokenType Category of the token, like "social".
     * @param tokenValue The data stored in the token, like a link, given as bytes.
     * @param about A short description of the token.
     * @param validUntil Unix timestamp when the token expires. Must be in the future, or 0 for no expiry.
     * @return The id of the new token.
     */
    function createToken(
        string calldata tokenName,
        string calldata tokenType,
        bytes calldata tokenValue,
        string calldata about,
        uint256 validUntil
    ) external payable returns (uint256) {
        uint256 rootId = ownerToRootId[msg.sender];
        if (rootId == 0) revert Errors.NoRootIdentity();
        if (!rootIdentities[rootId].isActive) revert Errors.RootDeactivated();
        if (validUntil != 0 && validUntil <= block.timestamp) revert Errors.InvalidExpiry();

        uint256 tokenId = _nextId(DataTypes.TokenType.SUB);
        _mint(msg.sender, tokenId);

        tokens[tokenId] = DataTypes.Token({
            tokenId: tokenId,
            parentRootId: rootId,
            tokenName: tokenName,
            tokenType: tokenType,
            tokenValue: tokenValue,
            about: about,
            validUntil: validUntil,
            createdAt: block.timestamp,
            totalAttestationCount: 0,
            revokedCount: 0,
            isFlagged: false,
            flagCount: 0,
            transferCount: 0
        });

        _walletTokenIndex[msg.sender][tokenId] = walletTokens[msg.sender].length;
        walletTokens[msg.sender].push(tokenId);
        _rootTokenIndex[rootId][tokenId] = rootToTokenIds[rootId].length;
        rootToTokenIds[rootId].push(tokenId);
        transferHistory[tokenId].push(msg.sender);

        emit Events.TokenCreated(tokenId, rootId, tokenName, tokenType);
        return tokenId;
    }

    /**
     * @notice Sends a token made with createToken at once. A profile token is only offered:
     *         it moves when `sendingTo` calls acceptProfileTransfer, so no wallet gets a profile
     *         it did not ask for. A new offer cancels the previous one.
     * @param tokenId The token to send; the caller must hold it. Root tokens cannot be sent.
     * @param sendingTo The recipient.
     */
    function transferToken(uint256 tokenId, address sendingTo) external payable {
        if (ownerOf(tokenId) != msg.sender) revert Errors.NotHolder();
        if (tokenTypeOf(tokenId) == DataTypes.TokenType.ROOT) revert Errors.CannotTransferRoot();
        if (sendingTo == msg.sender) revert Errors.SelfTransfer();
        if (sendingTo == address(0)) revert Errors.ZeroAddress();

        if (tokenTypeOf(tokenId) == DataTypes.TokenType.PROFILE) {
            if (ownerToRootId[sendingTo] == 0) revert Errors.RecipientHasNoRoot();
            // Checked again on accept, as the recipient may get a profile in between
            if (hasProfile[sendingTo]) revert Errors.RecipientAlreadyHasProfile();
            address previous = pendingProfileTransfer[tokenId];
            if (previous != address(0)) emit Events.ProfileTransferCancelled(tokenId, msg.sender, previous);
            pendingProfileTransfer[tokenId] = sendingTo;
            emit Events.ProfileTransferOffered(tokenId, msg.sender, sendingTo);
            return;
        }

        if (tokens[tokenId].validUntil != 0 && tokens[tokenId].validUntil < block.timestamp) {
            revert Errors.TokenExpired();
        }
        _moveToken(msg.sender, sendingTo, tokenId);
    }

    /**
     * @notice Takes a profile token offered to the caller with transferToken.
     * @param tokenId The offered profile token.
     */
    function acceptProfileTransfer(uint256 tokenId) external payable {
        address recipient = pendingProfileTransfer[tokenId];
        if (recipient == address(0)) revert Errors.NoPendingProfileTransfer();
        if (recipient != msg.sender) revert Errors.NotPendingProfileRecipient();
        if (hasProfile[msg.sender]) revert Errors.RecipientAlreadyHasProfile();

        delete pendingProfileTransfer[tokenId];
        address from = ownerOf(tokenId);
        hasProfile[from] = false;
        hasProfile[msg.sender] = true;
        _moveToken(from, msg.sender, tokenId);
    }

    /**
     * @notice Withdraws the pending offer of a profile token held by the caller.
     * @param tokenId The offered profile token.
     */
    function cancelProfileTransfer(uint256 tokenId) external payable {
        if (ownerOf(tokenId) != msg.sender) revert Errors.NotHolder();
        address recipient = pendingProfileTransfer[tokenId];
        if (recipient == address(0)) revert Errors.NoPendingProfileTransfer();

        delete pendingProfileTransfer[tokenId];
        emit Events.ProfileTransferCancelled(tokenId, msg.sender, recipient);
    }

    /**
     * @notice Deletes a token you hold. Burning a profile also frees its username and cancels any pending offer,
     *         but the wallet that created the profile can never create another one.
     * @param tokenId The token to burn. Root identities can't be burned.
     */
    function burnToken(uint256 tokenId) external payable {
        if (ownerOf(tokenId) != msg.sender) revert Errors.NotHolder();
        if (tokenTypeOf(tokenId) == DataTypes.TokenType.ROOT) revert Errors.NotToken();

        // Burning a profile clears the wallet's profile flag and pending offer, and cleans up ProfileSystem state
        if (tokenTypeOf(tokenId) == DataTypes.TokenType.PROFILE) {
            hasProfile[msg.sender] = false;
            address recipient = pendingProfileTransfer[tokenId];
            if (recipient != address(0)) {
                delete pendingProfileTransfer[tokenId];
                emit Events.ProfileTransferCancelled(tokenId, msg.sender, recipient);
            }
            if (profileSystem != address(0)) {
                IProfileSystem(profileSystem).cleanupBurnedProfile(tokenId);
            }
        }

        uint256 rootId = tokens[tokenId].parentRootId;

        // Remove from wallet tracking
        _removeFromWalletList(msg.sender, tokenId);

        // Remove from root's token list
        _removeFromRootTokenList(rootId, tokenId);

        // Clear token data so burned tokens cannot be attested/flagged
        delete tokens[tokenId];

        // Burn the ERC721 token (permanent destruction)
        _burn(tokenId);

        emit Events.TokenBurned(tokenId, rootId);
    }

    // Transfer Control

    function _update(address to, uint256 tokenId, address auth) internal override returns (address) {
        address from = _ownerOf(tokenId);

        // Allow mints (from = 0) and burns (to = 0) unconditionally
        if (from != address(0) && to != address(0)) {
            // Root tokens: NEVER transferable
            if (tokenTypeOf(tokenId) == DataTypes.TokenType.ROOT) {
                revert Errors.RootNonTransferable();
            }
            // Other tokens move only through transferToken(); profile tokens through acceptProfileTransfer()
            if (!_internalTransferActive) {
                revert Errors.UseTransferToken();
            }
        }

        return super._update(to, tokenId, auth);
    }

    //  Abstract Hook Implementations

    // Shared (AttestationModule + FlagModule)
    function _getCallerRootId() internal view override(AttestationModule, FlagModule) returns (uint256) {
        return ownerToRootId[msg.sender];
    }

    function _isEstablishedRoot(uint256 rootId) internal view override(AttestationModule, FlagModule) returns (bool) {
        return block.timestamp >= rootIdentities[rootId].createdAt + MIN_ROOT_AGE;
    }

    // AttestationModule hooks
    function _requireTokenActive(uint256 id) internal view override(AttestationModule, FlagModule) {
        // Existence first, so unknown ids revert NotToken rather than InvalidTokenId
        if (!_tokenExists(id) || tokenTypeOf(id) == DataTypes.TokenType.ROOT) revert Errors.NotToken();
        if (tokens[id].validUntil != 0 && tokens[id].validUntil < block.timestamp) {
            revert Errors.TokenExpired();
        }
    }

    function _requireNotSelfAttestation(uint256 attesterRootId, uint256 tokenId) internal view override {
        uint256 ownerRootId = ownerToRootId[ownerOf(tokenId)];
        // The creator too, or they could park the token on another wallet, attest it and take it back
        if (attesterRootId == ownerRootId || attesterRootId == tokens[tokenId].parentRootId) {
            revert Errors.CannotAttestOwnToken();
        }
    }

    function _incrementTotalAttestationCount(uint256 tokenId) internal override {
        tokens[tokenId].totalAttestationCount++;
    }

    function _incrementRevokedCount(uint256 tokenId) internal override {
        tokens[tokenId].revokedCount++;
    }

    function _getTokenValidUntil(uint256 id) internal view override returns (uint256) {
        return tokens[id].validUntil;
    }

    function _tokenExists(uint256 id) internal view override returns (bool) {
        return _ownerOf(id) != address(0);
    }

    // bridges AttestationModule and FlagModule
    function _checkFlaggingThreshold(uint256 tokenId) internal override(AttestationModule) {
        _checkFlaggingThresholdInternal(tokenId);
    }

    // FlagModule shared hook
    function _countRevokedAttestations(uint256 tokenId) internal view override(FlagModule) returns (uint256) {
        return tokens[tokenId].revokedCount;
    }

    // FlagModule hooks

    function _incrementFlagCount(uint256 id) internal override {
        tokens[id].flagCount++;
    }

    function _getFlagCount(uint256 id) internal view override returns (uint256) {
        return tokens[id].flagCount;
    }

    function _setFlagged(uint256 id, bool flagged) internal override {
        tokens[id].isFlagged = flagged;
    }

    function _getTotalAttestationCount(uint256 id) internal view override returns (uint256) {
        return tokens[id].totalAttestationCount;
    }

    function _requireNotSelfFlag(uint256 callerRootId, uint256 tokenId) internal view override {
        uint256 ownerRootId = ownerToRootId[ownerOf(tokenId)];
        if (callerRootId == ownerRootId) revert Errors.CannotFlagOwnToken();
    }

    // Internal Helpers

    function _nextId(DataTypes.TokenType t) private returns (uint256) {
        uint256 serial = ++minted[uint256(t)];
        // Caps each type at 1e10 - 1 mints
        if (serial >= SERIAL_SPACE) revert Errors.IdSpaceExhausted();
        return (uint256(t) + 1) * SERIAL_SPACE + ((serial * MIX + uint256(t) * SALT) % SERIAL_SPACE);
    }

    function _moveToken(address from, address to, uint256 tokenId) private {
        // Record transfer
        transferHistory[tokenId].push(to);
        tokens[tokenId].transferCount++;

        // Update wallet indices
        _removeFromWalletList(from, tokenId);
        _walletTokenIndex[to][tokenId] = walletTokens[to].length;
        walletTokens[to].push(tokenId);

        // Execute controlled transfer
        _internalTransferActive = true;
        _transfer(from, to, tokenId);
        _internalTransferActive = false;

        emit Events.TokenTransferred(tokenId, from, to);
    }

    function _removeFromWalletList(address wallet, uint256 tokenId) internal {
        uint256[] storage list = walletTokens[wallet];
        uint256 index = _walletTokenIndex[wallet][tokenId];
        uint256 lastIndex = list.length - 1;

        if (index != lastIndex) {
            uint256 lastTokenId = list[lastIndex];
            list[index] = lastTokenId;
            _walletTokenIndex[wallet][lastTokenId] = index;
        }

        list.pop();
        delete _walletTokenIndex[wallet][tokenId];
    }

    function _removeFromRootTokenList(uint256 rootId, uint256 tokenId) internal {
        uint256[] storage list = rootToTokenIds[rootId];
        uint256 index = _rootTokenIndex[rootId][tokenId];
        uint256 lastIndex = list.length - 1;

        if (index != lastIndex) {
            uint256 lastTokenId = list[lastIndex];
            list[index] = lastTokenId;
            _rootTokenIndex[rootId][lastTokenId] = index;
        }

        list.pop();
        delete _rootTokenIndex[rootId][tokenId];
    }

    // View Functions

    /**
     * @notice Tells you the type of a token from its id. It doesn't check if the token exists.
     * @param id The token id to check.
     * @return ROOT, SUB or PROFILE.
     */
    function tokenTypeOf(uint256 id) public pure returns (DataTypes.TokenType) {
        uint256 tag = id / SERIAL_SPACE;
        if (tag == 0 || tag > 3) revert Errors.InvalidTokenId();
        return DataTypes.TokenType(tag - 1);
    }

    /**
     * @notice Turns a token id into its readable form, like 20901699435 into "tk-0901699435".
     * @param id The token id to format.
     * @return The id with an id-, tk- or pf- prefix.
     */
    function formatTokenId(uint256 id) public pure returns (string memory) {
        DataTypes.TokenType t = tokenTypeOf(id);
        bytes memory out = bytes(
            t == DataTypes.TokenType.ROOT
                ? "id-0000000000"
                : t == DataTypes.TokenType.SUB
                    ? "tk-0000000000"
                    : "pf-0000000000"
        );
        uint256 n = id % SERIAL_SPACE;
        for (uint256 i = out.length; n > 0; n /= 10) {
            out[--i] = bytes1(uint8(48 + (n % 10)));
        }
        return string(out);
    }

    /**
     * @notice Gives wallets a label for the token, like "DIT Profile pf-2463525193".
     * @dev Uses no user-provided text, so the JSON needs no escaping.
     * @param tokenId The token to look up. It must exist.
     * @return A data URI with the token's label as base64 JSON.
     */
    function tokenURI(uint256 tokenId) public view override returns (string memory) {
        _requireOwned(tokenId);
        DataTypes.TokenType t = tokenTypeOf(tokenId);
        string memory label = t == DataTypes.TokenType.ROOT
            ? "Root Identity"
            : t == DataTypes.TokenType.SUB
                ? "Token"
                : "Profile";
        bytes memory json = bytes(string.concat('{"name":"DIT ', label, " ", formatTokenId(tokenId), '"}'));
        return string.concat("data:application/json;base64,", Base64.encode(json));
    }

    /**
     * @notice Lists the tokens created under a root identity, even if someone else holds them now.
     * @param rootId The root identity to look up.
     * @return Ids of its tokens and profile tokens that haven't been burned.
     */
    function getTokensForRoot(uint256 rootId) external view returns (uint256[] memory) {
        return rootToTokenIds[rootId];
    }

    /**
     * @notice Lists the tokens a wallet currently holds.
     * @param wallet The wallet address to look up.
     * @return Ids of its tokens and profile token. The root identity isn't included.
     */
    function getWalletTokens(address wallet) external view returns (uint256[] memory) {
        return walletTokens[wallet];
    }

    /**
     * @notice Lists the attestations on a token one page at a time, along with each attester's name.
     * @param tokenId The token to look up.
     * @param activeOnly Set to true to skip revoked and expired attestations.
     * @param offset How many matching attestations to skip.
     * @param limit The most attestations to return.
     * @return page The attestations in this page with each attester's display name.
     * @return total Total number of matching attestations.
     */
    function getAttestersDetailed(
        uint256 tokenId,
        bool activeOnly,
        uint256 offset,
        uint256 limit
    ) external view returns (DataTypes.AttesterView[] memory page, uint256 total) {
        DataTypes.Attestation[] storage all = _attestations[tokenId];

        for (uint256 i = 0; i < all.length; i++) {
            if (!activeOnly || _isAttestationActive(all[i])) total++;
        }

        if (offset >= total || limit == 0) return (new DataTypes.AttesterView[](0), total);

        uint256 remaining = total - offset;
        uint256 size = limit < remaining ? limit : remaining;
        page = new DataTypes.AttesterView[](size);

        uint256 seen = 0;
        uint256 filled = 0;
        for (uint256 i = 0; i < all.length && filled < size; i++) {
            DataTypes.Attestation storage attestation = all[i];
            if (activeOnly && !_isAttestationActive(attestation)) continue;
            if (seen++ < offset) continue;

            DataTypes.RootIdentity storage root = rootIdentities[attestation.attesterTokenId];
            page[filled++] = DataTypes.AttesterView({ attestation: attestation, displayName: root.displayName });
        }
    }

    /**
     * @notice Finds the profile token a wallet currently holds.
     * @param wallet The wallet address to look up.
     * @return The profile token id, or 0 if the wallet has no profile.
     */
    function getProfileTokenId(address wallet) public view returns (uint256) {
        uint256[] storage ids = walletTokens[wallet];
        for (uint256 i = 0; i < ids.length; i++) {
            if (tokenTypeOf(ids[i]) == DataTypes.TokenType.PROFILE) return ids[i];
        }
        return 0;
    }

    /**
     * @notice Shows everyone who has held a token.
     * @param tokenId The token to look up.
     * @return The holders in order, starting with the first one. Empty for root identities and unknown ids.
     */
    function getTransferHistory(uint256 tokenId) external view returns (address[] memory) {
        return transferHistory[tokenId];
    }

    /**
     * @notice Gets the details of a root identity.
     * @param rootId The root identity to look up.
     * @return Its wallet, name, creation time, active status and how many unburned tokens came from it.
     */
    function getRootIdentityView(uint256 rootId) external view returns (DataTypes.RootIdentityView memory) {
        DataTypes.RootIdentity storage r = rootIdentities[rootId];
        return
            DataTypes.RootIdentityView({
                tokenId: r.tokenId,
                walletAddress: r.walletAddress,
                displayName: r.displayName,
                createdAt: r.createdAt,
                isActive: r.isActive,
                tokenCount: rootToTokenIds[rootId].length
            });
    }
}
