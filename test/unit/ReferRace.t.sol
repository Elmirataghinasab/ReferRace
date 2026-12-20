// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {ReferRace} from "../../src/ReferRace.sol";
import {Token} from "../../src/Token.sol";
import {Deploy} from "../../script/Deploy.s.sol";

/// Behaves like mainnet USDT: 6 decimals and transfer functions that return nothing.
contract NoReturnUSDT {
    uint8 public constant decimals = 6;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
    }

    function approve(address spender, uint256 amount) external {
        allowance[msg.sender][spender] = amount;
    }

    function transfer(address to, uint256 amount) external {
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
    }

    function transferFrom(address from, address to, uint256 amount) external {
        allowance[from][msg.sender] -= amount;
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
    }
}

contract ReferRaceTest is Test {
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

    // ---------- helpers ----------
    function _join(address user, address referrer, uint256 amount) internal {
        deal(address(token), user, amount * unit);
        vm.startPrank(user);
        token.approve(address(race), amount * unit);
        race.participate(referrer, amount);
        vm.stopPrank();
    }

    function _expectJoinRevert(address user, address referrer, uint256 amount, bytes4 err) internal {
        deal(address(token), user, amount * unit);
        vm.startPrank(user);
        token.approve(address(race), amount * unit);
        vm.expectRevert(err);
        race.participate(referrer, amount);
        vm.stopPrank();
    }

    function _endRound() internal {
        vm.warp(race.endTime());
    }

    // ---------- deployment ----------
    function test_Constructor() public view {
        assertEq(race.getOwner(), owner);
        assertEq(race.getUser(0), owner);
        assertTrue(race.isMember(owner));
        assertEq(race.getUsersCount(), 1);
        assertEq(race.endTime(), block.timestamp + 1 days);
        assertEq(unit, 1e18);
    }

    function test_RevertWhen_InvalidConstructorParameters() public {
        vm.expectRevert(ReferRace.ReferRace_InvalidParameters.selector);
        new ReferRace(address(0), 1 days);
        vm.expectRevert(ReferRace.ReferRace_InvalidParameters.selector);
        new ReferRace(address(token), 0);
    }

    function test_DeployScript() public {
        (ReferRace deployed, address tokenAddress) = new Deploy().run();
        assertEq(address(deployed.token()), tokenAddress);
        assertEq(deployed.endTime(), block.timestamp + 1 days);
    }

    // ---------- participate ----------
    function test_Participate() public {
        address alice = makeAddr("alice");
        _join(alice, owner, 150);

        assertTrue(race.isMember(alice));
        assertEq(race.getUser(1), alice);
        assertEq(race.getReferralCount(owner), 1);
        assertEq(token.balanceOf(address(race)), 150 * unit);
        assertEq(token.balanceOf(alice), 0);
    }

    function test_RevertWhen_AmountBelowMinimum() public {
        _expectJoinRevert(makeAddr("a"), owner, 99, ReferRace.ReferRace_PleaseSendMoreToken.selector);
    }

    function test_RevertWhen_NoReferral() public {
        _expectJoinRevert(makeAddr("a"), address(0), 100, ReferRace.ReferRace_YouCannotEnterWithoutReferralId.selector);
    }

    function test_RevertWhen_ReferralNotMember() public {
        _expectJoinRevert(makeAddr("a"), makeAddr("stranger"), 100, ReferRace.ReferRace_YourReferralIdIsWrong.selector);
    }

    function test_RevertWhen_JoiningTwice() public {
        address alice = makeAddr("alice");
        _join(alice, owner, 100);
        _expectJoinRevert(alice, owner, 100, ReferRace.ReferRace_YouHaveParticipatedBefore.selector);
    }

    function test_RevertWhen_OwnerJoins() public {
        _expectJoinRevert(owner, owner, 100, ReferRace.ReferRace_YouHaveParticipatedBefore.selector);
    }

    function test_RevertWhen_JoiningAfterRoundEnds() public {
        _endRound();
        _expectJoinRevert(makeAddr("late"), owner, 100, ReferRace.ReferRace_RoundIsOver.selector);
    }

    // ---------- reward ----------
    function test_RevertWhen_RewardBeforeEnd() public {
        vm.expectRevert(ReferRace.ReferRace_ThisIsNotTheTimeForDistribution.selector);
        race.reward();
    }

    function test_Reward_SingleWinner() public {
        address alice = makeAddr("alice");
        _join(alice, owner, 100);
        _join(makeAddr("b"), alice, 100);
        _join(makeAddr("c"), alice, 100);
        _join(makeAddr("d"), alice, 100);
        _endRound();

        race.reward();

        // alice: 3 referrals x 20 tokens
        assertEq(token.balanceOf(alice), 60 * unit);
        assertEq(token.balanceOf(owner), 340 * unit);
        assertEq(token.balanceOf(address(race)), 0);
        address[] memory winners = race.getWinners();
        assertEq(winners.length, 1);
        assertEq(winners[0], alice);
    }

    function test_Reward_MultipleWinnersShareTheTop() public {
        address alice = makeAddr("alice");
        address bob = makeAddr("bob");
        _join(alice, owner, 100); // owner: 1
        _join(bob, owner, 100); // owner: 2
        _join(makeAddr("c"), alice, 100);
        _join(makeAddr("d"), alice, 100); // alice: 2
        _join(makeAddr("e"), bob, 100);
        _join(makeAddr("f"), bob, 100); // bob: 2
        _endRound();

        race.reward();

        assertEq(race.getWinners().length, 3); // owner, alice, bob all have 2
        assertEq(token.balanceOf(alice), 40 * unit);
        assertEq(token.balanceOf(bob), 40 * unit);
        assertEq(token.balanceOf(owner), 600 * unit - 80 * unit); // own prize + rest
    }

    function test_Reward_WithNoPlayersSendsNothing() public {
        _endRound();
        race.reward();
        assertEq(race.getWinners().length, 0);
        assertTrue(race.isRewarded());
    }

    function test_RevertWhen_RewardingTwice() public {
        _join(makeAddr("a"), owner, 100);
        _endRound();
        race.reward();
        vm.expectRevert(ReferRace.ReferRace_AlreadyRewarded.selector);
        race.reward();
    }

    function test_Reward_EmitsEvents() public {
        address alice = makeAddr("alice");
        _join(alice, owner, 100);
        _join(makeAddr("b"), alice, 100);
        _endRound();
        // owner and alice both have 1 referral
        vm.expectEmit(true, false, false, true);
        emit ReferRace.WinnerPaid(owner, 1, 20 * unit);
        vm.expectEmit(true, false, false, true);
        emit ReferRace.WinnerPaid(alice, 1, 20 * unit);
        vm.expectEmit(false, false, false, true);
        emit ReferRace.Rewarded(2, 1, 160 * unit);
        race.reward();
    }

    // ---------- real-world token ----------
    function test_WorksWithUSDTStyleToken() public {
        NoReturnUSDT usdt = new NoReturnUSDT();
        vm.prank(owner);
        ReferRace usdtRace = new ReferRace(address(usdt), 1 days);
        assertEq(usdtRace.getTokenUnit(), 1e6);

        address alice = makeAddr("alice");
        address bob = makeAddr("bob");
        usdt.mint(alice, 100e6);
        usdt.mint(bob, 250e6);
        vm.startPrank(alice);
        usdt.approve(address(usdtRace), 100e6);
        usdtRace.participate(owner, 100);
        vm.stopPrank();
        vm.startPrank(bob);
        usdt.approve(address(usdtRace), 250e6);
        usdtRace.participate(alice, 250);
        vm.stopPrank();

        vm.warp(usdtRace.endTime());
        usdtRace.reward();

        assertEq(usdt.balanceOf(alice), 20e6);
        assertEq(usdt.balanceOf(owner), 20e6 + 310e6);
        assertEq(usdt.balanceOf(address(usdtRace)), 0);
    }
}
