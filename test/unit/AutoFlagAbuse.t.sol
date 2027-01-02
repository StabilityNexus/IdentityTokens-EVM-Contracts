// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.24;

import { BaseTest } from "../utils/BaseTest.sol";

/// @dev End-to-end check of the 20 aged roots Sybil auto-flag scenario described in docs/ARCHITECTURE.md.
contract AutoFlagAbuseTest is BaseTest {
    function test_20AgedRootsFromOneControllerAutoFlagOnSeventhRevoke() public {
        _root(alice, "Alice");
        uint256 victim = _token(alice);

        // One controller creates 20 roots and ages them past MIN_ROOT_AGE.
        uint160 start = 0x1000;
        for (uint160 i = 0; i < 20; i++) {
            _root(address(start + i), "");
        }
        _ageRoots();

        for (uint160 i = 0; i < 20; i++) {
            vm.prank(address(start + i));
            identitySystem.attestToken(victim, 365 days);
        }

        (, , , , , , , , uint256 totalBefore, uint256 revokedBefore, bool flaggedBefore, , ) = identitySystem.tokens(
            victim
        );
        assertEq(totalBefore, 20);
        assertEq(revokedBefore, 0);
        assertFalse(flaggedBefore);

        // 7 * 3 >= 20, so the flag appears on the 7th revoke, not before.
        for (uint160 i = 0; i < 7; i++) {
            vm.prank(address(start + i));
            identitySystem.revokeAttestation(victim);

            (, , , , , , , , , uint256 revoked, bool isFlagged, , ) = identitySystem.tokens(victim);
            assertEq(revoked, i + 1);
            if (i < 6) {
                assertFalse(isFlagged);
            } else {
                assertTrue(isFlagged);
            }
        }

        (
            ,
            ,
            ,
            ,
            ,
            ,
            ,
            ,
            uint256 totalAfter,
            uint256 revokedAfter,
            bool flaggedAfter,
            uint256 flagCountAfter,

        ) = identitySystem.tokens(victim);
        assertEq(totalAfter, 20);
        assertEq(revokedAfter, 7);
        assertTrue(flaggedAfter);
        assertEq(flagCountAfter, 1);

        // More revokes cannot clear the flag or trigger a second auto flag.
        for (uint160 i = 7; i < 20; i++) {
            vm.prank(address(start + i));
            identitySystem.revokeAttestation(victim);
        }
        (, , , , , , , , , uint256 finalRevoked, bool finalFlagged, uint256 finalFlagCount, ) = identitySystem.tokens(
            victim
        );
        assertEq(finalRevoked, 20);
        assertTrue(finalFlagged);
        assertEq(finalFlagCount, 1);

        // Nothing clears the flag while the token lives. Burning deletes the token record itself.
        vm.prank(alice);
        identitySystem.burnToken(victim);
        (
            ,
            ,
            ,
            ,
            ,
            ,
            ,
            ,
            uint256 burnedTotal,
            uint256 burnedRevoked,
            bool burnedFlagged,
            uint256 burnedFlagCount,

        ) = identitySystem.tokens(victim);
        assertEq(burnedTotal, 0);
        assertEq(burnedRevoked, 0);
        assertFalse(burnedFlagged);
        assertEq(burnedFlagCount, 0);
        assertEq(identitySystem.getAttestations(victim).length, 20);
    }
}
