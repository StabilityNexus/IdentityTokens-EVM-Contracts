// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.24;

import { CommonBase } from "forge-std/Base.sol";
import { BaseTest } from "../utils/BaseTest.sol";
import { IdentitySystem } from "../../src/IdentitySystem.sol";

/// @dev Makes valid index-changing calls and records each token's original root and burn state.
contract TokenIndexHandler is CommonBase {
    IdentitySystem internal immutable identity;
    address[3] public actors;
    uint256[3] public rootIds;
    uint256[] public tracked;
    mapping(uint256 => uint256) public parentRoot;
    mapping(uint256 => bool) public burned;
    uint256 public profileId;

    constructor(IdentitySystem _identity, address[3] memory _actors, uint256 _profileId) {
        identity = _identity;
        actors = _actors;
        for (uint256 i = 0; i < actors.length; i++) rootIds[i] = identity.ownerToRootId(actors[i]);
        profileId = _profileId;
        _track(_profileId, rootIds[0]);
    }

    function trackedCount() external view returns (uint256) {
        return tracked.length;
    }

    function mintSub(uint8 actorSeed) external {
        uint256 actorIndex = uint256(actorSeed) % actors.length;
        vm.prank(actors[actorIndex]);
        uint256 tokenId = identity.createToken("invariant", "test", bytes(""), "", 0);
        _track(tokenId, rootIds[actorIndex]);
    }

    function transferSub(uint8 tokenSeed, uint8 recipientSeed) external {
        uint256 tokenId = _liveToken(tokenSeed, false);
        if (tokenId == 0) return;
        address from = identity.ownerOf(tokenId);
        address to = actors[uint256(recipientSeed) % actors.length];
        if (to == from) return;
        vm.prank(from);
        identity.transferToken(tokenId, to);
    }

    function transferProfile(uint8 recipientSeed) external {
        if (burned[profileId]) return;
        address from = identity.ownerOf(profileId);
        address to = actors[uint256(recipientSeed) % actors.length];
        if (to == from) return;
        vm.prank(from);
        identity.transferToken(profileId, to);
        vm.prank(to);
        identity.acceptProfileTransfer(profileId);
    }

    function burn(uint8 tokenSeed) external {
        uint256 tokenId = _liveToken(tokenSeed, true);
        if (tokenId == 0) return;
        vm.prank(identity.ownerOf(tokenId));
        identity.burnToken(tokenId);
        burned[tokenId] = true;
    }

    function _track(uint256 tokenId, uint256 rootId) internal {
        tracked.push(tokenId);
        parentRoot[tokenId] = rootId;
    }

    function _liveToken(uint8 seed, bool includeProfile) internal view returns (uint256) {
        for (uint256 i = 0; i < tracked.length; i++) {
            uint256 candidate = tracked[(uint256(seed) + i) % tracked.length];
            if (!burned[candidate] && (includeProfile || candidate != profileId)) return candidate;
        }
        return 0;
    }
}

contract TokenIndexesInvariantTest is BaseTest {
    TokenIndexHandler internal handler;

    function setUp() public override {
        super.setUp();
        uint256 profileId = _profile(alice, "alice");
        _root(bob, "Bob");
        _root(charlie, "Charlie");

        address[3] memory actors = [alice, bob, charlie];
        handler = new TokenIndexHandler(identitySystem, actors, profileId);
        targetContract(address(handler));
    }

    function invariant_TokenIndexesFollowTransfersAndBurns() public view {
        for (uint256 i = 0; i < handler.trackedCount(); i++) {
            uint256 tokenId = handler.tracked(i);
            bool isBurned = handler.burned(tokenId);
            uint256 parentRoot = handler.parentRoot(tokenId);
            address owner = isBurned ? address(0) : identitySystem.ownerOf(tokenId);

            for (uint256 actorIndex = 0; actorIndex < 3; actorIndex++) {
                address actor = handler.actors(actorIndex);
                uint256 rootId = handler.rootIds(actorIndex);
                assertEq(_count(identitySystem.getWalletTokens(actor), tokenId), !isBurned && actor == owner ? 1 : 0);
                assertEq(
                    _count(identitySystem.getTokensForRoot(rootId), tokenId),
                    !isBurned && rootId == parentRoot ? 1 : 0
                );
            }
        }
    }

    function _count(uint256[] memory ids, uint256 tokenId) internal pure returns (uint256 matches) {
        for (uint256 i = 0; i < ids.length; i++) if (ids[i] == tokenId) matches++;
    }
}

/// @dev Tracks distinct established attesters and revokers, including repeat attestations.
contract AttestationCountHandler is CommonBase {
    IdentitySystem internal immutable identity;
    uint256 public immutable tokenId;
    address[4] public attesters;
    bool[4] public active;
    bool[4] public countedAttester;
    bool[4] public countedRevoker;
    uint256 public expectedTotal;
    uint256 public expectedRevoked;

    constructor(IdentitySystem _identity, uint256 _tokenId, address[4] memory _attesters) {
        identity = _identity;
        tokenId = _tokenId;
        attesters = _attesters;
    }

    function attest(uint8 actorSeed) external {
        uint256 index = uint256(actorSeed) % attesters.length;
        if (active[index]) return;
        vm.prank(attesters[index]);
        identity.attestToken(tokenId, 365 days);
        active[index] = true;
        if (!countedAttester[index]) {
            countedAttester[index] = true;
            expectedTotal++;
        }
    }

    function revoke(uint8 actorSeed) external {
        uint256 index = uint256(actorSeed) % attesters.length;
        if (!active[index]) return;
        vm.prank(attesters[index]);
        identity.revokeAttestation(tokenId);
        active[index] = false;
        if (!countedRevoker[index]) {
            countedRevoker[index] = true;
            expectedRevoked++;
        }
    }
}

contract AttestationCountsInvariantTest is BaseTest {
    AttestationCountHandler internal handler;
    uint256 internal tokenId;

    function setUp() public override {
        super.setUp();
        _root(alice, "Alice");
        tokenId = _token(alice);
        address[4] memory attesters = [address(101), address(102), address(103), address(104)];
        for (uint256 i = 0; i < attesters.length; i++) _root(attesters[i], "");
        _ageRoots();

        handler = new AttestationCountHandler(identitySystem, tokenId, attesters);
        targetContract(address(handler));
    }

    function invariant_RevokedCountNeverExceedsCountedAttesters() public view {
        (, , , , , , , , uint256 total, uint256 revoked, , , ) = identitySystem.tokens(tokenId);
        assertEq(total, handler.expectedTotal());
        assertEq(revoked, handler.expectedRevoked());
        assertLe(revoked, total);
    }
}
