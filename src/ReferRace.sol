// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

/// @title ReferRace
/// @notice A one-round referral competition paid in an ERC20 token (e.g. USDT).
///         - During the round, anyone can join with a deposit of at least
///           MIN_DEPOSIT tokens, using an existing member as their referrer.
///         - When the round ends, `reward()` can be called once: the member(s)
///           with the most referrals receive REWARD_PER_REFERRAL tokens for each
///           referral, and everything left goes to the owner.
contract ReferRace {
    using SafeERC20 for IERC20;

    ////////// errors //////////
    error ReferRace_PleaseSendMoreToken();
    error ReferRace_YouCannotEnterWithoutReferralId();
    error ReferRace_YourReferralIdIsWrong();
    error ReferRace_YouHaveParticipatedBefore();
    error ReferRace_RoundIsOver();
    error ReferRace_ThisIsNotTheTimeForDistribution();
    error ReferRace_AlreadyRewarded();
    error ReferRace_InvalidParameters();

    ////////// events //////////
    event Participated(address indexed user, address indexed referrer, uint256 amount);
    event WinnerPaid(address indexed winner, uint256 referrals, uint256 amount);
    event Rewarded(uint256 winnersCount, uint256 topReferrals, uint256 ownerAmount);

    ////////// constants //////////
    uint256 public constant MIN_DEPOSIT = 100; // whole tokens
    uint256 public constant REWARD_PER_REFERRAL = 20; // whole tokens

    ////////// state //////////
    IERC20 public immutable token;
    uint256 private immutable i_unit; // 10 ** token decimals
    address private immutable i_owner;
    uint256 public immutable startTime;
    uint256 public immutable endTime;

    address[] private s_users;
    mapping(address => bool) private s_isMember;
    mapping(address => uint256) private s_referrals;
    address[] private s_winners;
    bool private s_rewarded;

    /// @param tokenAddress Payment token.
    /// @param duration     Length of the round in seconds.
    constructor(address tokenAddress, uint256 duration) {
        if (tokenAddress == address(0) || duration == 0) revert ReferRace_InvalidParameters();
        token = IERC20(tokenAddress);
        i_unit = 10 ** IERC20Metadata(tokenAddress).decimals();
        i_owner = msg.sender;
        startTime = block.timestamp;
        endTime = block.timestamp + duration;

        // The owner is the first member, so the first players have someone to use as referrer.
        s_users.push(msg.sender);
        s_isMember[msg.sender] = true;
    }

    /// @notice Join the round under `referralId` with a deposit of `amount` whole tokens.
    /// @dev Approve `amount * 10**decimals` tokens to this contract first.
    function participate(address referralId, uint256 amount) external {
        if (block.timestamp >= endTime) revert ReferRace_RoundIsOver();
        if (s_isMember[msg.sender]) revert ReferRace_YouHaveParticipatedBefore();
        if (amount < MIN_DEPOSIT) revert ReferRace_PleaseSendMoreToken();
        if (referralId == address(0)) revert ReferRace_YouCannotEnterWithoutReferralId();
        if (!s_isMember[referralId]) revert ReferRace_YourReferralIdIsWrong();

        s_isMember[msg.sender] = true;
        s_users.push(msg.sender);
        s_referrals[referralId]++;
        emit Participated(msg.sender, referralId, amount);

        token.safeTransferFrom(msg.sender, address(this), amount * i_unit);
    }

    /// @notice Ends the round: pays the top referrer(s) and sends the rest to the owner.
    ///         Callable once by anyone after the round ends.
    function reward() external {
        if (block.timestamp < endTime) revert ReferRace_ThisIsNotTheTimeForDistribution();
        if (s_rewarded) revert ReferRace_AlreadyRewarded();
        s_rewarded = true;

        uint256 top;
        uint256 length = s_users.length;
        for (uint256 i = 0; i < length; i++) {
            uint256 count = s_referrals[s_users[i]];
            if (count > top) top = count;
        }

        if (top > 0) {
            for (uint256 i = 0; i < length; i++) {
                address user = s_users[i];
                if (s_referrals[user] == top) s_winners.push(user);
            }
            uint256 prize = top * REWARD_PER_REFERRAL * i_unit;
            for (uint256 i = 0; i < s_winners.length; i++) {
                token.safeTransfer(s_winners[i], prize);
                emit WinnerPaid(s_winners[i], top, prize);
            }
        }

        uint256 rest = token.balanceOf(address(this));
        if (rest > 0) token.safeTransfer(i_owner, rest);
        emit Rewarded(s_winners.length, top, rest);
    }

    ////////// getters //////////
    function getOwner() external view returns (address) {
        return i_owner;
    }

    function getUser(uint256 index) external view returns (address) {
        return s_users[index];
    }

    function getUsersCount() external view returns (uint256) {
        return s_users.length;
    }

    function isMember(address user) external view returns (bool) {
        return s_isMember[user];
    }

    function getReferralCount(address user) external view returns (uint256) {
        return s_referrals[user];
    }

    function getWinners() external view returns (address[] memory) {
        return s_winners;
    }

    function isRewarded() external view returns (bool) {
        return s_rewarded;
    }

    function getTokenUnit() external view returns (uint256) {
        return i_unit;
    }
}
