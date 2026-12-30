// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.24;

import { CommonBase } from "forge-std/Base.sol";
import { BaseTest } from "../utils/BaseTest.sol";
import { IdentitySystem } from "../../src/IdentitySystem.sol";
import { ProfileSystem } from "../../src/ProfileSystem.sol";
import { DataTypes } from "../../src/libraries/DataTypes.sol";
import { Errors } from "../../src/libraries/Errors.sol";

/// @dev Keeps offers pending across calls instead of combining the offer and acceptance in one action.
contract PendingProfileTransferHandler is CommonBase {
    IdentitySystem internal immutable identity;
    ProfileSystem internal immutable profile;
    uint256 public immutable profileId;
    address[3] public actors;
    address public expectedOwner;
    address public expectedPending;
    mapping(address => uint256) public selfMintedProfile;
    uint256 public acceptedCount;

    constructor(IdentitySystem _identity, ProfileSystem _profile, uint256 _profileId, address[3] memory _actors) {
        identity = _identity;
        profile = _profile;
        profileId = _profileId;
        actors = _actors;
        expectedOwner = _actors[0];
    }

    function offer(uint8 recipientSeed) external {
        address to = actors[uint256(recipientSeed) % actors.length];
        if (to == expectedOwner || identity.hasProfile(to)) return;
        vm.prank(expectedOwner);
        identity.transferToken(profileId, to);
        expectedPending = to;
    }

    function cancel() external {
        if (expectedPending == address(0)) return;
        vm.prank(expectedOwner);
        identity.cancelProfileTransfer(profileId);
        expectedPending = address(0);
    }

    function accept() external {
        address to = expectedPending;
        if (to == address(0)) return;
        vm.prank(to);
        if (selfMintedProfile[to] != 0) {
            vm.expectRevert(Errors.RecipientAlreadyHasProfile.selector);
            identity.acceptProfileTransfer(profileId);
            return;
        }
        identity.acceptProfileTransfer(profileId);
        expectedOwner = to;
        expectedPending = address(0);
        acceptedCount++;
    }

    function rejectWrongRecipient(uint8 actorSeed) external {
        if (expectedPending == address(0)) return;
        address caller = actors[uint256(actorSeed) % actors.length];
        if (caller == expectedPending) return;
        vm.prank(caller);
        vm.expectRevert(Errors.NotPendingProfileRecipient.selector);
        identity.acceptProfileTransfer(profileId);
    }

    function mintWhilePending() external {
        address to = expectedPending;
        // Leave Charlie eligible so offer/accept sequences can continue after Bob mints.
        if (to != actors[1] || profile.hasMintedProfile(to)) return;

        DataTypes.ProfileMetadata memory metadata;
        metadata.name = "Bob";
        metadata.username = "bob";
        vm.prank(to);
        selfMintedProfile[to] = profile.createProfile(metadata, new DataTypes.LinkUpdate[](0));
    }
}

contract PendingProfileTransferInvariantTest is BaseTest {
    PendingProfileTransferHandler internal handler;
    uint256 internal profileId;
    uint256 internal originalRoot;

    function setUp() public override {
        super.setUp();
        profileId = _profile(alice, "alice");
        originalRoot = identitySystem.ownerToRootId(alice);
        _root(bob, "Bob");
        _root(charlie, "Charlie");

        address[3] memory actors = [alice, bob, charlie];
        handler = new PendingProfileTransferHandler(identitySystem, profileSystem, profileId, actors);
        targetContract(address(handler));
    }

    function invariant_PendingOfferPreservesOwnershipUntilAccepted() public view {
        address owner = handler.expectedOwner();
        assertEq(identitySystem.ownerOf(profileId), owner);
        assertEq(identitySystem.pendingProfileTransfer(profileId), handler.expectedPending());

        for (uint256 i = 0; i < 3; i++) {
            address actor = handler.actors(i);
            uint256 rootId = identitySystem.ownerToRootId(actor);
            uint256 expectedProfileId = actor == owner ? profileId : handler.selfMintedProfile(actor);
            assertEq(identitySystem.hasProfile(actor), expectedProfileId != 0);
            assertEq(identitySystem.getProfileTokenId(actor), expectedProfileId);
            assertEq(_count(identitySystem.getWalletTokens(actor), profileId), actor == owner ? 1 : 0);
            assertEq(_count(identitySystem.getTokensForRoot(rootId), profileId), rootId == originalRoot ? 1 : 0);
        }

        address[] memory history = identitySystem.getTransferHistory(profileId);
        assertEq(history.length, handler.acceptedCount() + 1);
        assertEq(history[history.length - 1], owner);
        (, , , , , , , , , , , , uint256 transferCount) = identitySystem.tokens(profileId);
        assertEq(transferCount, handler.acceptedCount());
        assertEq(profileSystem.usernameToProfileTokenId("alice"), profileId);
    }

    function test_Fuzz_BurnClearsPendingAfterOfferSequence(bytes16 actions, uint8 rawSteps) public {
        uint256 steps = bound(rawSteps, 1, 16);
        for (uint256 i = 0; i < steps; i++) {
            uint8 choice = uint8(actions[i]) % 3;
            if (choice == 2) {
                if (identitySystem.pendingProfileTransfer(profileId) == address(0)) continue;
                vm.prank(alice);
                identitySystem.cancelProfileTransfer(profileId);
            } else {
                vm.prank(alice);
                identitySystem.transferToken(profileId, choice == 0 ? bob : charlie);
            }
        }

        address finalRecipient = uint8(actions[15]) % 2 == 0 ? bob : charlie;
        vm.prank(alice);
        identitySystem.transferToken(profileId, finalRecipient);
        assertEq(identitySystem.pendingProfileTransfer(profileId), finalRecipient);

        vm.prank(alice);
        identitySystem.burnToken(profileId);
        assertEq(identitySystem.pendingProfileTransfer(profileId), address(0));
        assertFalse(identitySystem.hasProfile(alice));
        assertEq(identitySystem.getProfileTokenId(alice), 0);
        assertEq(_count(identitySystem.getWalletTokens(alice), profileId), 0);
        assertEq(_count(identitySystem.getTokensForRoot(originalRoot), profileId), 0);
        assertFalse(profileSystem.usernameTaken("alice"));
        assertEq(profileSystem.usernameToProfileTokenId("alice"), 0);
        vm.expectRevert();
        identitySystem.ownerOf(profileId);
    }

    function _count(uint256[] memory ids, uint256 tokenId) internal pure returns (uint256 matches) {
        for (uint256 i = 0; i < ids.length; i++) if (ids[i] == tokenId) matches++;
    }
}
