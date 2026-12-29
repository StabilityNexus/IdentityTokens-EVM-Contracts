// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.24;

import { DataTypes } from "./libraries/DataTypes.sol";
import { Errors } from "./libraries/Errors.sol";
import { Events } from "./libraries/Events.sol";

interface IIdentitySystem {
    function mintProfileToken(address to) external returns (uint256);
    function hasProfile(address user) external view returns (bool);
    function ownerOf(uint256 tokenId) external view returns (address);
}

contract ProfileSystem {
    // State

    IIdentitySystem public immutable identitySystem;
    mapping(string => bool) public usernameTaken;
    mapping(address => bool) public hasMintedProfile;
    mapping(uint256 => DataTypes.ProfileMetadata) public profiles;
    mapping(string => uint256) public usernameToProfileTokenId;

    // Custom links, edited by index so changing one link rewrites only that entry; an empty url is a gap
    mapping(uint256 => DataTypes.ProfileLink[]) internal _links;

    // Constructor

    constructor(address _identitySystem) {
        identitySystem = IIdentitySystem(_identitySystem);
    }

    // Profile Creation

    /**
     * @notice Creates the caller's one-time profile and mints its profile token.
     * @param data Profile metadata; `name` and a valid, unique `username` are required.
     * @param links Initial custom links, appended in order (index 0, 1, 2, ...).
     * @return The minted profile token id.
     */
    function createProfile(
        DataTypes.ProfileMetadata calldata data,
        DataTypes.LinkUpdate[] calldata links
    ) external payable returns (uint256) {
        if (bytes(data.name).length == 0) revert Errors.ProfileNameRequired();
        if (bytes(data.username).length < 3) revert Errors.ProfileUsernameTooShort();
        if (bytes(data.username).length > 32) revert Errors.ProfileUsernameTooLong();

        _validateUsername(data.username);

        // Uniqueness check
        if (usernameTaken[data.username]) revert Errors.ProfileUsernameTaken();
        if (hasMintedProfile[msg.sender] || identitySystem.hasProfile(msg.sender)) {
            revert Errors.AlreadyMintedProfile();
        }

        // State update
        usernameTaken[data.username] = true;
        hasMintedProfile[msg.sender] = true;

        // Mint via IdentitySystem
        uint256 tokenId = identitySystem.mintProfileToken(msg.sender);

        // Store metadata
        profiles[tokenId] = data;
        _applyLinks(tokenId, links);

        // Store username → tokenId reverse lookup
        usernameToProfileTokenId[data.username] = tokenId;

        emit Events.ProfileCreated(tokenId, msg.sender, data.username);
        return tokenId;
    }

    // Profile Editing

    /**
     * @notice Edits only the given fields and links of a profile; untouched data is not rewritten.
     * @dev The username cannot be edited (ProfileField has no USERNAME member).
     * @param tokenId The profile token id; the caller must currently own it.
     * @param fields Fields to overwrite. Setting NAME to an empty string reverts.
     * @param links Links to write by index; index == length appends, an empty url clears the link.
     */
    function updateProfile(
        uint256 tokenId,
        DataTypes.FieldUpdate[] calldata fields,
        DataTypes.LinkUpdate[] calldata links
    ) external payable {
        DataTypes.ProfileMetadata storage profile = profiles[tokenId];
        // Every profile has a username, so an empty one means burned, never created, or not a profile token
        if (bytes(profile.username).length == 0) revert Errors.ProfileNotFound();
        if (identitySystem.ownerOf(tokenId) != msg.sender) revert Errors.NotProfileOwner();

        for (uint256 i = 0; i < fields.length; i++) {
            _setField(profile, fields[i].field, fields[i].value);
        }
        _applyLinks(tokenId, links);

        emit Events.ProfileUpdated(tokenId);
    }

    // Profile Burn Cleanup (called by IdentitySystem when a profile token is burned)

    /**
     * @notice Clears a burned profile's data and frees its username. Only IdentitySystem can call this.
     * @param tokenId The burned profile token.
     */
    function cleanupBurnedProfile(uint256 tokenId) external {
        if (msg.sender != address(identitySystem)) revert Errors.OnlyIdentitySystem();

        DataTypes.ProfileMetadata storage profile = profiles[tokenId];
        string memory username = profile.username;

        // Release the username reservation so it can be claimed by someone else
        if (bytes(username).length > 0) {
            delete usernameTaken[username];
            delete usernameToProfileTokenId[username];
        }

        // Clear metadata. Links are left in place: deleting an unbounded list could run out of gas
        // and block the burn. Token ids are never reused and getLinks checks the profile, so they stay unreachable.
        delete profiles[tokenId];

        // Note: hasMintedProfile stays true — permanent mint guard (user already used their one-time mint)
    }

    // Dev Fee (settings live in IdentitySystem, which withdraws through here)

    /**
     * @notice Sends all donations held in this contract to one address. Only IdentitySystem can call this.
     * @param to The address that receives the donations.
     */
    function sweepDevFees(address to) external {
        if (msg.sender != address(identitySystem)) revert Errors.OnlyIdentitySystem();

        (bool ok, ) = to.call{ value: address(this).balance }("");
        if (!ok) revert Errors.DevFeeTransferFailed();
    }

    // View Functions

    /**
     * @notice Gets the details of a profile. Use getLinks to read its custom links.
     * @param tokenId The profile token id.
     * @return The profile details, or empty fields if the profile doesn't exist.
     */
    function getProfile(uint256 tokenId) external view returns (DataTypes.ProfileMetadata memory) {
        return profiles[tokenId];
    }

    /**
     * @notice Returns one page of a profile's custom links; gaps have an empty url.
     * @param tokenId The profile token id.
     * @param offset Index of the first link to return.
     * @param limit Maximum number of links to return.
     * @return page Links `offset` .. `offset + page.length - 1`.
     * @return total Number of stored links, gaps included; 0 for a burned or unknown profile.
     */
    function getLinks(
        uint256 tokenId,
        uint256 offset,
        uint256 limit
    ) external view returns (DataTypes.ProfileLink[] memory page, uint256 total) {
        if (bytes(profiles[tokenId].username).length == 0) return (page, 0);

        DataTypes.ProfileLink[] storage all = _links[tokenId];
        total = all.length;
        if (offset >= total) return (page, total);

        uint256 remaining = total - offset;
        uint256 size = limit < remaining ? limit : remaining;

        page = new DataTypes.ProfileLink[](size);
        for (uint256 i = 0; i < size; i++) {
            page[i] = all[offset + i];
        }
    }

    // Internal Helpers

    function _setField(
        DataTypes.ProfileMetadata storage profile,
        DataTypes.ProfileField field,
        string calldata value
    ) internal {
        if (field == DataTypes.ProfileField.NAME) {
            if (bytes(value).length == 0) revert Errors.ProfileNameRequired();
            profile.name = value;
        } else if (field == DataTypes.ProfileField.NATIONALITY) {
            profile.nationality = value;
        } else if (field == DataTypes.ProfileField.GITHUB) {
            profile.github = value;
        } else if (field == DataTypes.ProfileField.EMAIL) {
            profile.email = value;
        } else if (field == DataTypes.ProfileField.DISCORD) {
            profile.discord = value;
        } else if (field == DataTypes.ProfileField.X_DOT_COM) {
            profile.xDotCom = value;
        } else if (field == DataTypes.ProfileField.WEBSITE) {
            profile.websitePortfolioLink = value;
        } else if (field == DataTypes.ProfileField.ENS) {
            profile.ens = value;
        } else {
            profile.avatarId = value; // ProfileField.AVATAR
        }
    }

    function _applyLinks(uint256 tokenId, DataTypes.LinkUpdate[] calldata updates) internal {
        DataTypes.ProfileLink[] storage links = _links[tokenId];

        for (uint256 i = 0; i < updates.length; i++) {
            DataTypes.LinkUpdate calldata update = updates[i];
            bool clear = bytes(update.url).length == 0;

            if (update.index == links.length && !clear) {
                links.push();
            } else if (update.index >= links.length) {
                revert Errors.InvalidLinkIndex();
            }

            if (clear) {
                delete links[update.index];
            } else {
                DataTypes.ProfileLink storage stored = links[update.index];
                stored.label = update.label;
                stored.url = update.url;
            }
        }

        // Drop cleared links at the end so the list never ends in gaps
        while (links.length > 0 && bytes(links[links.length - 1].url).length == 0) {
            links.pop();
        }
    }

    function _validateUsername(string calldata username) internal pure {
        bytes memory b = bytes(username);
        for (uint256 i = 0; i < b.length; i++) {
            bytes1 char = b[i];
            bool valid = (char >= 0x61 && char <= 0x7A) || // a-z
                (char >= 0x30 && char <= 0x39) || // 0-9
                char == 0x2E || // .
                char == 0x5F; // _
            if (!valid) revert Errors.InvalidProfileUsernameChar();
        }
    }
}
