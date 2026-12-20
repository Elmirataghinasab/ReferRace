// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {ReferRace} from "../../src/ReferRace.sol";
import {Token} from "../../src/Token.sol";

contract ReferRaceFuzzTest is Test {
    ReferRace race;
    Token token;
    address owner = makeAddr("owner");
    uint256 unit;

    function setUp() public {
        vm.startPrank(owner);
        token = new Token(0);
        race = new ReferRace(address(token), 1 days);
        vm.stopPrank();
        unit = race.getTokenUnit();
    }

    function _join(address user, address referrer, uint256 amount) internal {
        deal(address(token), user, amount * unit);
        vm.startPrank(user);
        token.approve(address(race), amount * unit);
        race.participate(referrer, amount);
        vm.stopPrank();
    }

    function testFuzz_AnyAmountAboveMinimumIsAccepted(uint256 amount) public {
        amount = bound(amount, race.MIN_DEPOSIT(), 1e12);
        _join(makeAddr("a"), owner, amount);
        assertEq(token.balanceOf(address(race)), amount * unit);
    }

    function testFuzz_AmountBelowMinimumReverts(uint256 amount) public {
        amount = bound(amount, 0, race.MIN_DEPOSIT() - 1);
        address a = makeAddr("a");
        vm.prank(a);
        vm.expectRevert(ReferRace.ReferRace_PleaseSendMoreToken.selector);
        race.participate(owner, amount);
    }

    function testFuzz_UnknownReferrerReverts(address referrer) public {
        vm.assume(referrer != owner && referrer != address(0));
        vm.prank(makeAddr("a"));
        vm.expectRevert(ReferRace.ReferRace_YourReferralIdIsWrong.selector);
        race.participate(referrer, 100);
    }

    /// Builds a random referral tree, then checks that the winners are exactly the
    /// members with the most referrals, each gets 20 tokens per referral, the owner
    /// gets the rest, and no tokens are created or lost.
    function testFuzz_RewardPaysTopReferrersAndConservesTokens(uint256 seed, uint8 players) public {
        uint256 n = bound(players, 1, 30);
        address[] memory members = new address[](n + 1);
        members[0] = owner;
        uint256 deposited;

        for (uint256 i = 1; i <= n; i++) {
            uint256 r = uint256(keccak256(abi.encode(seed, i)));
            address referrer = members[r % i];
            uint256 amount = bound(r >> 128, 100, 1000);
            members[i] = address(uint160(0x10000 + i));
            _join(members[i], referrer, amount);
            deposited += amount * unit;
        }

        uint256 top;
        for (uint256 i = 0; i <= n; i++) {
            uint256 c = race.getReferralCount(members[i]);
            if (c > top) top = c;
        }

        vm.warp(race.endTime());
        race.reward();

        uint256 total;
        uint256 expectedWinners;
        for (uint256 i = 0; i <= n; i++) {
            uint256 bal = token.balanceOf(members[i]);
            total += bal;
            if (i > 0 && race.getReferralCount(members[i]) == top) {
                expectedWinners++;
                assertEq(bal, top * 20 * unit);
            } else if (i > 0) {
                assertEq(bal, 0);
            }
        }
        if (race.getReferralCount(owner) == top) expectedWinners++;

        assertEq(race.getWinners().length, expectedWinners);
        assertEq(total, deposited);
        assertEq(token.balanceOf(address(race)), 0);
    }
}
