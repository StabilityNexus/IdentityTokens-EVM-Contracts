// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.24;

import { DataTypes } from "../libraries/DataTypes.sol";
import { Errors } from "../libraries/Errors.sol";
import { Events } from "../libraries/Events.sol";

abstract contract AttestationModule {
    // Attestation storage: tokenId → array of all attestations
    mapping(uint256 => DataTypes.Attestation[]) internal _attestations;

    // Quick lookup: attesterRootId → tokenId → index in _attestations array
    mapping(uint256 => mapping(uint256 => uint256)) internal _activeAttestationIndex;

    // Whether the attester currently has a non-revoked, non-expired attestation
    mapping(uint256 => mapping(uint256 => bool)) internal _hasActiveAttestation;

    // Reverse index: attesterRootId → list of tokenIds they've ever attested
    mapping(uint256 => uint256[]) internal _attesterTokenIds;

    // Whether the attester has ever attested this token (for dedup of reverse index)
    mapping(uint256 => mapping(uint256 => bool)) internal _attesterTracked;

    mapping(uint256 => mapping(uint256 => bool)) internal _attesterCounted;

    mapping(uint256 => mapping(uint256 => bool)) internal _revokerCounted;

    // External Functions

    /**
     * @notice Vouches for someone else's token for a limited time. You need a root identity to do this.
     * @param tokenId The token to attest. You can't attest a token you created or currently hold.
     * @param duration How long it lasts, in seconds. Must be above 0 and is cut short if the token expires first.
     */
    function attestToken(uint256 tokenId, uint256 duration) external payable {
        uint256 attesterRootId = _getCallerRootId();
        if (attesterRootId == 0) revert Errors.NoRootIdentity();

        _requireTokenActive(tokenId);
        _requireNotSelfAttestation(attesterRootId, tokenId);

        if (_hasActiveAttestation[attesterRootId][tokenId]) {
            DataTypes.Attestation storage prev = _attestations[tokenId][
                _activeAttestationIndex[attesterRootId][tokenId]
            ];
            if (_isAttestationActive(prev)) revert Errors.AlreadyAttested();
        }

        uint256 expiresAt = block.timestamp + duration;
        uint256 tokenValidUntil = _getTokenValidUntil(tokenId);
        if (tokenValidUntil != 0 && expiresAt > tokenValidUntil) {
            expiresAt = tokenValidUntil;
        }
        if (expiresAt <= block.timestamp) revert Errors.TokenExpiresTooSoon();

        uint256 newIndex = _attestations[tokenId].length;

        _attestations[tokenId].push(
            DataTypes.Attestation({
                attesterTokenId: attesterRootId,
                attesterAddress: msg.sender,
                timestamp: block.timestamp,
                revokedAt: 0,
                expiresAt: expiresAt
            })
        );

        _activeAttestationIndex[attesterRootId][tokenId] = newIndex;
        _hasActiveAttestation[attesterRootId][tokenId] = true;

        // Track in reverse index (only once per attester-token pair)
        if (!_attesterTracked[attesterRootId][tokenId]) {
            _attesterTokenIds[attesterRootId].push(tokenId);
            _attesterTracked[attesterRootId][tokenId] = true;
        }

        // Young roots can attest, but only established ones count toward auto-flag
        if (!_attesterCounted[attesterRootId][tokenId] && _isEstablishedRoot(attesterRootId)) {
            _attesterCounted[attesterRootId][tokenId] = true;
            _incrementTotalAttestationCount(tokenId);
        }

        emit Events.AttestationGiven(attesterRootId, tokenId, expiresAt);
    }

    /**
     * @notice Takes back your active attestation on a token.
     * @param tokenId The token you attested.
     */
    function revokeAttestation(uint256 tokenId) external payable {
        uint256 attesterRootId = _getCallerRootId();
        if (attesterRootId == 0) revert Errors.NoRootIdentity();
        // Burned tokens keep their attestation records; revoking them would write into deleted token data
        if (!_tokenExists(tokenId)) revert Errors.NotToken();

        if (!_hasActiveAttestation[attesterRootId][tokenId]) revert Errors.NoActiveAttestation();

        uint256 attestationIndex = _activeAttestationIndex[attesterRootId][tokenId];
        DataTypes.Attestation storage e = _attestations[tokenId][attestationIndex];

        // Verify the cached attestation is actually still active
        if (e.attesterTokenId != attesterRootId) revert Errors.NotYourAttestation();
        if (e.revokedAt != 0) revert Errors.AlreadyRevoked();
        if (e.expiresAt <= block.timestamp) revert Errors.AttestationExpired();

        e.revokedAt = block.timestamp;

        _hasActiveAttestation[attesterRootId][tokenId] = false;

        if (_attesterCounted[attesterRootId][tokenId] && !_revokerCounted[attesterRootId][tokenId]) {
            _revokerCounted[attesterRootId][tokenId] = true;
            _incrementRevokedCount(tokenId);
        }

        emit Events.AttestationRevoked(attesterRootId, tokenId, attestationIndex);

        _checkFlaggingThreshold(tokenId);
    }

    // View Functions

    /**
     * @notice Lists every attestation ever given to a token.
     * @param tokenId The token to look up.
     * @return All attestations, including revoked and expired ones.
     */
    function getAttestations(uint256 tokenId) external view returns (DataTypes.Attestation[] memory) {
        return _attestations[tokenId];
    }

    /**
     * @notice Lists the attestations on a token that are still active.
     * @param tokenId The token to look up.
     * @return Attestations that are neither revoked nor expired. These remain even after the token is burned.
     */
    function getActiveAttestations(uint256 tokenId) external view returns (DataTypes.Attestation[] memory) {
        DataTypes.Attestation[] storage all = _attestations[tokenId];

        uint256 activeCount = 0;
        for (uint256 i = 0; i < all.length; i++) {
            if (_isAttestationActive(all[i])) {
                activeCount++;
            }
        }

        DataTypes.Attestation[] memory result = new DataTypes.Attestation[](activeCount);
        uint256 j = 0;
        for (uint256 i = 0; i < all.length; i++) {
            if (_isAttestationActive(all[i])) {
                result[j++] = all[i];
            }
        }
        return result;
    }

    /**
     * @notice Counts the attestations on a token that are still active.
     * @param tokenId The token to look up.
     * @return Count of attestations that are neither revoked nor expired, even if the token is burned.
     */
    function getActiveAttestationCount(uint256 tokenId) external view returns (uint256) {
        DataTypes.Attestation[] storage all = _attestations[tokenId];
        uint256 activeCount = 0;
        for (uint256 i = 0; i < all.length; i++) {
            if (_isAttestationActive(all[i])) {
                activeCount++;
            }
        }
        return activeCount;
    }

    /**
     * @notice Lists the tokens a root identity is currently vouching for.
     * @param attesterRootId The root identity of the attester.
     * @return tokenIds Ids of unburned tokens where this attester has an active attestation.
     */
    function getAttestationsByAttester(uint256 attesterRootId) external view returns (uint256[] memory tokenIds) {
        uint256[] storage allIds = _attesterTokenIds[attesterRootId];

        uint256 count = 0;
        for (uint256 i = 0; i < allIds.length; i++) {
            if (_hasLiveAttestation(attesterRootId, allIds[i])) count++;
        }

        tokenIds = new uint256[](count);
        uint256 j = 0;
        for (uint256 i = 0; i < allIds.length; i++) {
            if (_hasLiveAttestation(attesterRootId, allIds[i])) tokenIds[j++] = allIds[i];
        }
    }

    /**
     * @notice Lists the attestations on a token one page at a time, including revoked and expired ones.
     * @param tokenId The token to look up.
     * @param offset How many attestations to skip.
     * @param limit The most attestations to return.
     * @return page The attestations in this page.
     * @return total Total number of attestations on the token.
     */
    function getAttestationsPaged(
        uint256 tokenId,
        uint256 offset,
        uint256 limit
    ) external view returns (DataTypes.Attestation[] memory page, uint256 total) {
        DataTypes.Attestation[] storage all = _attestations[tokenId];
        total = all.length;

        if (offset >= total || limit == 0) return (new DataTypes.Attestation[](0), total);

        uint256 remaining = total - offset;
        uint256 size = limit < remaining ? limit : remaining;

        page = new DataTypes.Attestation[](size);
        for (uint256 i = 0; i < size; i++) {
            page[i] = all[offset + i];
        }
    }

    /**
     * @notice Checks if a root identity is currently vouching for a token.
     * @param attesterRootId The root identity of the attester.
     * @param tokenId The token to check.
     * @return True if the attestation is active and the token hasn't been burned.
     */
    function hasAttested(uint256 attesterRootId, uint256 tokenId) external view returns (bool) {
        return _hasLiveAttestation(attesterRootId, tokenId);
    }

    // Internal Helpers

    // Active (not revoked, not expired) attestation on a token that has not been burned
    function _hasLiveAttestation(uint256 attesterRootId, uint256 tokenId) internal view returns (bool) {
        if (!_hasActiveAttestation[attesterRootId][tokenId] || !_tokenExists(tokenId)) return false;
        return _isAttestationActive(_attestations[tokenId][_activeAttestationIndex[attesterRootId][tokenId]]);
    }

    function _isAttestationActive(DataTypes.Attestation storage attestation) internal view returns (bool) {
        return attestation.revokedAt == 0 && attestation.expiresAt > block.timestamp;
    }

    // Abstract Hooks

    function _getCallerRootId() internal view virtual returns (uint256);

    function _requireTokenActive(uint256 id) internal view virtual;

    function _requireNotSelfAttestation(uint256 attesterRootId, uint256 tokenId) internal view virtual;

    function _incrementTotalAttestationCount(uint256 tokenId) internal virtual;

    function _checkFlaggingThreshold(uint256 tokenId) internal virtual;

    function _incrementRevokedCount(uint256 tokenId) internal virtual;

    function _getTokenValidUntil(uint256 id) internal view virtual returns (uint256);

    function _tokenExists(uint256 id) internal view virtual returns (bool);

    function _isEstablishedRoot(uint256 rootId) internal view virtual returns (bool);
}
