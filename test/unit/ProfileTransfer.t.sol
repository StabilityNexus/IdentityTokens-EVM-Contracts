// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.24;

import { BaseTest } from "../utils/BaseTest.sol";
import { StdStorage, stdStorage } from "forge-std/StdStorage.sol";
import { Errors } from "../../src/libraries/Errors.sol";
import { Events } from "../../src/libraries/Events.sol";

/// @dev Profile tokens move in two steps: transferToken offers, the recipient accepts.
contract ProfileTransferTest is BaseTest {
    using stdStorage for StdStorage;
    function _offer(uint256 profileId, address from, address to) internal {
        vm.prank(from);
        identitySystem.transferToken(profileId, to);
    }

    // Offer

    function test_TransferToken_ProfileOnlyOffers() public {
        uint256 profileId = _profile(alice, "alice");

        _root(bob, "Bob");
        vm.expectEmit(true, true, true, true, address(identitySystem));
        emit Events.ProfileTransferOffered(profileId, alice, bob);
        _offer(profileId, alice, bob);

        assertEq(identitySystem.pendingProfileTransfer(profileId), bob);
        assertEq(identitySystem.ownerOf(profileId), alice);
        assertTrue(identitySystem.hasProfile(alice));
        assertFalse(identitySystem.hasProfile(bob));
        assertEq(identitySystem.getTransferHistory(profileId).length, 1);
        (, , , , , , , , , , , , uint256 transferCount) = identitySystem.tokens(profileId);
        assertEq(transferCount, 0);
        assertEq(identitySystem.getWalletTokens(bob).length, 0);
    }

    // The bug in #110: an offer must not stop the recipient from creating their own profile
    function test_CreateProfile_WhileOfferPending() public {
        uint256 profileId = _profile(alice, "alice");
        _root(bob, "Bob");
        _offer(profileId, alice, bob);

        vm.prank(bob);
        uint256 bobProfileId = profileSystem.createProfile(_meta("Bob", "bob"), _noLinks());

        assertEq(identitySystem.ownerOf(bobProfileId), bob);
        assertEq(identitySystem.ownerOf(profileId), alice);
    }

    function test_TransferToken_ProfileNewOfferReplacesOld() public {
        uint256 profileId = _profile(alice, "alice");
        _root(bob, "Bob");
        _offer(profileId, alice, bob);

        _root(charlie, "Charlie");
        vm.expectEmit(true, true, true, true, address(identitySystem));
        emit Events.ProfileTransferCancelled(profileId, alice, bob);
        vm.expectEmit(true, true, true, true, address(identitySystem));
        emit Events.ProfileTransferOffered(profileId, alice, charlie);
        _offer(profileId, alice, charlie);

        assertEq(identitySystem.pendingProfileTransfer(profileId), charlie);

        vm.prank(bob);
        vm.expectRevert(Errors.NotPendingProfileRecipient.selector);
        identitySystem.acceptProfileTransfer(profileId);

        vm.prank(charlie);
        identitySystem.acceptProfileTransfer(profileId);
        assertEq(identitySystem.ownerOf(profileId), charlie);
    }

    function test_RevertIf_TransferToken_ProfileRecipientHasNoRoot() public {
        uint256 profileId = _profile(alice, "alice");

        vm.prank(alice);
        vm.expectRevert(Errors.NoRootIdentity.selector);
        identitySystem.transferToken(profileId, bob);

        assertEq(identitySystem.pendingProfileTransfer(profileId), address(0));
        assertEq(identitySystem.ownerOf(profileId), alice);

        _root(bob, "Bob");
        _offer(profileId, alice, bob);
        assertEq(identitySystem.pendingProfileTransfer(profileId), bob);
    }

    function test_RevertIf_TransferToken_RootlessRecipientPreservesPreviousOffer() public {
        uint256 profileId = _profile(alice, "alice");
        _root(bob, "Bob");
        _offer(profileId, alice, bob);

        vm.prank(alice);
        vm.expectRevert(Errors.NoRootIdentity.selector);
        identitySystem.transferToken(profileId, charlie);

        assertEq(identitySystem.pendingProfileTransfer(profileId), bob);
        assertEq(identitySystem.ownerOf(profileId), alice);
    }

    function test_RevertIf_TransferToken_RecipientHasProfile() public {
        uint256 profileId = _profile(alice, "alice");
        _profile(bob, "bob");

        vm.prank(alice);
        vm.expectRevert(Errors.RecipientAlreadyHasProfile.selector);
        identitySystem.transferToken(profileId, bob);
    }

    // Accept

    function test_AcceptProfileTransfer() public {
        uint256 profileId = _profile(alice, "alice");
        _root(bob, "Bob");
        _offer(profileId, alice, bob);

        vm.expectEmit(true, true, true, true, address(identitySystem));
        emit Events.TokenTransferred(profileId, alice, bob);
        vm.prank(bob);
        identitySystem.acceptProfileTransfer(profileId);

        assertEq(identitySystem.ownerOf(profileId), bob);
        assertEq(identitySystem.pendingProfileTransfer(profileId), address(0));
        assertFalse(identitySystem.hasProfile(alice));
        assertTrue(identitySystem.hasProfile(bob));
        assertEq(identitySystem.getProfileTokenId(bob), profileId);
        assertEq(identitySystem.getWalletTokens(alice).length, 0);

        address[] memory history = identitySystem.getTransferHistory(profileId);
        assertEq(history.length, 2);
        assertEq(history[1], bob);
        (, , , , , , , , , , , , uint256 transferCount) = identitySystem.tokens(profileId);
        assertEq(transferCount, 1);
    }

    function test_RevertIf_AcceptProfileTransfer_NotRecipient() public {
        uint256 profileId = _profile(alice, "alice");
        _root(bob, "Bob");
        _offer(profileId, alice, bob);

        vm.prank(charlie);
        vm.expectRevert(Errors.NotPendingProfileRecipient.selector);
        identitySystem.acceptProfileTransfer(profileId);

        vm.prank(alice);
        vm.expectRevert(Errors.NotPendingProfileRecipient.selector);
        identitySystem.acceptProfileTransfer(profileId);
    }

    function test_RevertIf_AcceptProfileTransfer_NoOffer() public {
        uint256 profileId = _profile(alice, "alice");

        vm.prank(bob);
        vm.expectRevert(Errors.NoPendingProfileTransfer.selector);
        identitySystem.acceptProfileTransfer(profileId);
    }

    function test_RevertIf_AcceptProfileTransfer_RecipientHasNoRoot() public {
        uint256 profileId = _profile(alice, "alice");
        _root(bob, "Bob");
        _offer(profileId, alice, bob);

        // No public action removes a root today. Simulate lost eligibility after the offer
        // to verify that acceptance enforces the rule independently.
        stdstore.target(address(identitySystem)).sig("ownerToRootId(address)").with_key(bob).checked_write(uint256(0));

        vm.prank(bob);
        vm.expectRevert(Errors.NoRootIdentity.selector);
        identitySystem.acceptProfileTransfer(profileId);

        assertEq(identitySystem.pendingProfileTransfer(profileId), bob);
        assertEq(identitySystem.ownerOf(profileId), alice);
        assertFalse(identitySystem.hasProfile(bob));
    }

    function test_RevertIf_AcceptProfileTransfer_RecipientHasProfile() public {
        uint256 profileId = _profile(alice, "alice");
        _root(bob, "Bob");
        _offer(profileId, alice, bob);
        vm.prank(bob);
        profileSystem.createProfile(_meta("Bob", "bob"), _noLinks()); // Bob made his own while the offer was pending

        vm.prank(bob);
        vm.expectRevert(Errors.RecipientAlreadyHasProfile.selector);
        identitySystem.acceptProfileTransfer(profileId);
    }

    function test_RevertIf_CreateProfile_AfterTransfer() public {
        uint256 profileId = _profile(alice, "alice");
        _root(bob, "Bob");
        _offer(profileId, alice, bob);
        vm.prank(bob);
        identitySystem.acceptProfileTransfer(profileId);

        // Alice gave hers away, but the mint guard is permanent
        vm.prank(alice);
        vm.expectRevert(Errors.AlreadyMintedProfile.selector);
        profileSystem.createProfile(_meta("Alice", "alice2"), _noLinks());

        // Bob now holds one
        vm.prank(bob);
        vm.expectRevert(Errors.AlreadyMintedProfile.selector);
        profileSystem.createProfile(_meta("Alice", "bob"), _noLinks());
    }

    // Cancel

    function test_CancelProfileTransfer() public {
        uint256 profileId = _profile(alice, "alice");
        _root(bob, "Bob");
        _offer(profileId, alice, bob);

        vm.expectEmit(true, true, true, true, address(identitySystem));
        emit Events.ProfileTransferCancelled(profileId, alice, bob);
        vm.prank(alice);
        identitySystem.cancelProfileTransfer(profileId);

        assertEq(identitySystem.pendingProfileTransfer(profileId), address(0));

        vm.prank(bob);
        vm.expectRevert(Errors.NoPendingProfileTransfer.selector);
        identitySystem.acceptProfileTransfer(profileId);
    }

    function test_RevertIf_CancelProfileTransfer_NotHolder() public {
        uint256 profileId = _profile(alice, "alice");
        _root(bob, "Bob");
        _offer(profileId, alice, bob);

        vm.prank(bob);
        vm.expectRevert(Errors.NotHolder.selector);
        identitySystem.cancelProfileTransfer(profileId);
    }

    function test_RevertIf_CancelProfileTransfer_NoOffer() public {
        uint256 profileId = _profile(alice, "alice");

        vm.prank(alice);
        vm.expectRevert(Errors.NoPendingProfileTransfer.selector);
        identitySystem.cancelProfileTransfer(profileId);
    }

    // Burn

    function test_BurnToken_ProfileClearsOffer() public {
        uint256 profileId = _profile(alice, "alice");
        _root(bob, "Bob");
        _offer(profileId, alice, bob);

        vm.expectEmit(true, true, true, true, address(identitySystem));
        emit Events.ProfileTransferCancelled(profileId, alice, bob);
        vm.prank(alice);
        identitySystem.burnToken(profileId);

        assertEq(identitySystem.pendingProfileTransfer(profileId), address(0));
        vm.prank(bob);
        vm.expectRevert(Errors.NoPendingProfileTransfer.selector);
        identitySystem.acceptProfileTransfer(profileId);
    }

    // Raw ERC721 transfers

    function test_RevertIf_TransferFrom_ProfileByApprovedOperator() public {
        uint256 profileId = _profile(alice, "alice");
        vm.prank(alice);
        identitySystem.approve(charlie, profileId);

        vm.startPrank(charlie);
        vm.expectRevert(Errors.UseTransferToken.selector);
        identitySystem.transferFrom(alice, bob, profileId);
        vm.expectRevert(Errors.UseTransferToken.selector);
        identitySystem.safeTransferFrom(alice, bob, profileId);
        vm.stopPrank();
    }

    // Tokens made with createToken still move at once

    function test_TransferToken_CreateTokenMovesAtOnce() public {
        _root(alice, "Alice");
        uint256 tokenId = _token(alice);

        vm.expectEmit(true, true, true, true, address(identitySystem));
        emit Events.TokenTransferred(tokenId, alice, bob);
        vm.prank(alice);
        identitySystem.transferToken(tokenId, bob);

        assertEq(identitySystem.ownerOf(tokenId), bob);
        assertEq(identitySystem.pendingProfileTransfer(tokenId), address(0));

        vm.prank(bob);
        vm.expectRevert(Errors.NoPendingProfileTransfer.selector);
        identitySystem.acceptProfileTransfer(tokenId);
    }
}
