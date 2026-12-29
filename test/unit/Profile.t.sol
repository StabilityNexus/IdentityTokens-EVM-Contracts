// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.24;

import { BaseTest } from "../utils/BaseTest.sol";
import { DataTypes } from "../../src/libraries/DataTypes.sol";
import { Errors } from "../../src/libraries/Errors.sol";

contract ProfileTest is BaseTest {
    function test_CreateProfile() public {
        _root(alice, "Alice");
        DataTypes.ProfileMetadata memory meta = DataTypes.ProfileMetadata({
            name: "Alice Nakamoto",
            username: "alice",
            nationality: "US",
            github: "https://github.com/alice",
            email: "alice@example.com",
            discord: "alice#1234",
            xDotCom: "@alice",
            websitePortfolioLink: "https://alice.dev",
            ens: "alice.eth",
            avatarId: ""
        });

        vm.prank(alice);
        uint256 profileId = profileSystem.createProfile(meta, _noLinks());

        assertEq(identitySystem.ownerOf(profileId), alice);
        assertEq(uint8(identitySystem.tokenTypeOf(profileId)), uint8(DataTypes.TokenType.PROFILE));
        assertTrue(identitySystem.hasProfile(alice));
        assertTrue(profileSystem.usernameTaken("alice"));
        assertTrue(profileSystem.hasMintedProfile(alice));
    }

    function test_CreateProfile_MinimalFields() public {
        _root(alice, "Alice");

        vm.prank(alice);
        uint256 profileId = profileSystem.createProfile(_meta("Alice", "alice"), _noLinks());

        assertEq(identitySystem.ownerOf(profileId), alice);
    }

    function test_CreateProfile_WithLinks() public {
        _root(alice, "Alice");
        DataTypes.LinkUpdate[] memory links = new DataTypes.LinkUpdate[](2);
        links[0] = DataTypes.LinkUpdate(0, "Farcaster", "https://warpcast.com/alice");
        links[1] = DataTypes.LinkUpdate(1, "Blog", "https://alice.blog");

        vm.prank(alice);
        uint256 profileId = profileSystem.createProfile(_meta("Alice", "alice"), links);

        DataTypes.ProfileLink[] memory stored = _storedLinks(profileId);
        assertEq(stored.length, 2);
        assertEq(stored[0].label, "Farcaster");
        assertEq(stored[0].url, "https://warpcast.com/alice");
        assertEq(stored[1].label, "Blog");
        assertEq(stored[1].url, "https://alice.blog");
    }

    function test_CreateProfile_MoreThanSixLinks() public {
        _root(alice, "Alice");

        vm.prank(alice);
        uint256 profileId = profileSystem.createProfile(_meta("Alice", "alice"), _numberedLinks(10));

        DataTypes.ProfileLink[] memory stored = _storedLinks(profileId);
        assertEq(stored.length, 10);
        assertEq(stored[0].label, "L0");
        assertEq(stored[9].label, "L9");
        assertEq(stored[9].url, "https://9.dev");
    }

    function test_Fuzz_GetLinks_PageMatchesStored(uint8 rawCount, uint8 rawOffset, uint8 rawLimit) public {
        uint32 count = uint32(bound(rawCount, 0, 12));
        uint256 offset = bound(rawOffset, 0, 15);
        uint256 limit = bound(rawLimit, 0, 15);
        _root(alice, "Alice");
        vm.prank(alice);
        uint256 profileId = profileSystem.createProfile(_meta("Alice", "alice"), _numberedLinks(count));

        (DataTypes.ProfileLink[] memory page, uint256 total) = profileSystem.getLinks(profileId, offset, limit);
        uint256 expectedLength = offset >= count
            ? 0
            : limit < count - offset
                ? limit
                : count - offset;
        assertEq(total, count);
        assertEq(page.length, expectedLength);
        for (uint256 i = 0; i < page.length; i++) {
            string memory index = vm.toString(offset + i);
            assertEq(page[i].label, string.concat("L", index));
            assertEq(page[i].url, string.concat("https://", index, ".dev"));
        }
    }

    function test_RevertIf_CreateProfile_NoName() public {
        _root(alice, "Alice");

        vm.prank(alice);
        vm.expectRevert(Errors.ProfileNameRequired.selector);
        profileSystem.createProfile(_meta("", "alice"), _noLinks());
    }

    function test_RevertIf_CreateProfile_UsernameTooShort() public {
        _root(alice, "Alice");

        vm.prank(alice);
        vm.expectRevert(Errors.ProfileUsernameTooShort.selector);
        profileSystem.createProfile(_meta("Alice", "ab"), _noLinks());
    }

    function test_RevertIf_CreateProfile_UsernameTooLong() public {
        _root(alice, "Alice");

        vm.prank(alice);
        vm.expectRevert(Errors.ProfileUsernameTooLong.selector);
        profileSystem.createProfile(_meta("Alice", "abcdefghijklmnopqrstuvwxyz0123456789"), _noLinks());
    }

    function test_RevertIf_CreateProfile_InvalidUsernameChar() public {
        _root(alice, "Alice");

        vm.prank(alice);
        vm.expectRevert(Errors.InvalidProfileUsernameChar.selector);
        profileSystem.createProfile(_meta("Alice", "alice!"), _noLinks());
    }

    function test_RevertIf_CreateProfile_UsernameTaken() public {
        _root(alice, "Alice");
        _root(bob, "Bob");
        vm.prank(alice);
        profileSystem.createProfile(_meta("Alice", "alice"), _noLinks());

        // Same username as Alice
        vm.prank(bob);
        vm.expectRevert(Errors.ProfileUsernameTaken.selector);
        profileSystem.createProfile(_meta("Bob", "alice"), _noLinks());
    }

    function test_RevertIf_CreateProfile_AlreadyMinted() public {
        _root(alice, "Alice");
        vm.prank(alice);
        profileSystem.createProfile(_meta("Alice", "alice"), _noLinks());

        vm.prank(alice);
        vm.expectRevert(Errors.AlreadyMintedProfile.selector);
        profileSystem.createProfile(_meta("Alice", "alice2"), _noLinks());
    }

    function test_GetProfile() public {
        _root(alice, "Alice");
        DataTypes.ProfileMetadata memory meta = DataTypes.ProfileMetadata({
            name: "Alice Nakamoto",
            username: "alice",
            nationality: "US",
            github: "https://github.com/alice",
            email: "alice@example.com",
            discord: "alice#1234",
            xDotCom: "@alice",
            websitePortfolioLink: "https://alice.dev",
            ens: "alice.eth",
            avatarId: "a07"
        });
        vm.prank(alice);
        uint256 profileId = profileSystem.createProfile(meta, _noLinks());

        DataTypes.ProfileMetadata memory stored = profileSystem.getProfile(profileId);

        assertEq(stored.name, "Alice Nakamoto");
        assertEq(stored.username, "alice");
        assertEq(stored.nationality, "US");
        assertEq(stored.github, "https://github.com/alice");
        assertEq(stored.email, "alice@example.com");
        assertEq(stored.discord, "alice#1234");
        assertEq(stored.xDotCom, "@alice");
        assertEq(stored.websitePortfolioLink, "https://alice.dev");
        assertEq(stored.ens, "alice.eth");
        assertEq(stored.avatarId, "a07");
    }

    function test_GetProfileTokenId() public {
        _root(alice, "Alice");

        assertEq(identitySystem.getProfileTokenId(alice), 0);

        DataTypes.ProfileMetadata memory meta = _meta("Alice", "alice");
        meta.nationality = "US";
        vm.prank(alice);
        uint256 profileId = profileSystem.createProfile(meta, _noLinks());

        assertEq(identitySystem.getProfileTokenId(alice), profileId);
    }

    function test_GetProfileTokenId_IgnoresRootAndSubTokens() public {
        _root(alice, "Alice");
        _token(alice);

        assertEq(identitySystem.getProfileTokenId(alice), 0);
    }

    function test_BurnToken_ProfileHidesLinks() public {
        _root(alice, "Alice");
        vm.prank(alice);
        uint256 profileId = profileSystem.createProfile(_meta("Alice", "alice"), _numberedLinks(3));

        vm.prank(alice);
        identitySystem.burnToken(profileId);

        (DataTypes.ProfileLink[] memory stored, uint256 total) = profileSystem.getLinks(profileId, 0, 10);
        assertEq(stored.length, 0);
        assertEq(total, 0);
        assertEq(profileSystem.getProfile(profileId).username, "");
        assertFalse(profileSystem.usernameTaken("alice"));
    }
    function test_Fuzz_CreateProfile_ValidUsernameLifecycle(bytes32 entropy, uint8 rawLength) public {
        uint256 length = bound(rawLength, 3, 32);
        bytes memory usernameBytes = new bytes(length);
        bytes memory alphabet = "abcdefghijklmnopqrstuvwxyz0123456789._";
        for (uint256 i = 0; i < length; i++) {
            usernameBytes[i] = alphabet[uint8(entropy[i]) % alphabet.length];
        }
        string memory username = string(usernameBytes);

        _root(alice, "Alice");
        _root(bob, "Bob");
        vm.prank(alice);
        uint256 profileId = profileSystem.createProfile(_meta("Alice", username), _noLinks());
        assertEq(profileSystem.getProfile(profileId).username, username);
        assertTrue(profileSystem.usernameTaken(username));
        assertEq(profileSystem.usernameToProfileTokenId(username), profileId);

        vm.prank(bob);
        vm.expectRevert(Errors.ProfileUsernameTaken.selector);
        profileSystem.createProfile(_meta("Bob", username), _noLinks());

        vm.prank(alice);
        identitySystem.burnToken(profileId);
        assertFalse(profileSystem.usernameTaken(username));
        assertEq(profileSystem.usernameToProfileTokenId(username), 0);

        vm.prank(bob);
        uint256 newProfileId = profileSystem.createProfile(_meta("Bob", username), _noLinks());
        assertEq(profileSystem.usernameToProfileTokenId(username), newProfileId);
        assertTrue(profileSystem.usernameTaken(username));
    }

    function test_Fuzz_CreateProfile_InvalidUsernameByte(uint8 rawByte, uint8 rawPosition) public {
        bytes1 invalid = bytes1(rawByte);
        vm.assume(
            !((invalid >= 0x61 && invalid <= 0x7A) ||
                (invalid >= 0x30 && invalid <= 0x39) ||
                invalid == 0x2E ||
                invalid == 0x5F)
        );
        bytes memory username = bytes("validname");
        username[bound(rawPosition, 0, username.length - 1)] = invalid;

        _root(alice, "Alice");
        vm.prank(alice);
        vm.expectRevert(Errors.InvalidProfileUsernameChar.selector);
        profileSystem.createProfile(_meta("Alice", string(username)), _noLinks());
        assertFalse(profileSystem.usernameTaken(string(username)));
    }

    function test_Fuzz_CreateProfile_UsernameLengthBoundaries(uint8 rawLength) public {
        uint256 length = bound(rawLength, 0, 35);
        bytes memory username = new bytes(length);
        for (uint256 i = 0; i < length; i++) username[i] = 0x61;

        _root(alice, "Alice");
        if (length < 3) {
            vm.prank(alice);
            vm.expectRevert(Errors.ProfileUsernameTooShort.selector);
            profileSystem.createProfile(_meta("Alice", string(username)), _noLinks());
        } else if (length > 32) {
            vm.prank(alice);
            vm.expectRevert(Errors.ProfileUsernameTooLong.selector);
            profileSystem.createProfile(_meta("Alice", string(username)), _noLinks());
        } else {
            vm.prank(alice);
            uint256 profileId = profileSystem.createProfile(_meta("Alice", string(username)), _noLinks());
            assertEq(profileSystem.usernameToProfileTokenId(string(username)), profileId);
        }
    }
}
