// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script} from "forge-std/Script.sol";
import {Token} from "../src/Token.sol";
import {ReferRace} from "../src/ReferRace.sol";

/// @notice Deploys ReferRace. Set TOKEN_ADDRESS to use an existing token (e.g. USDT);
///         otherwise a test Token with 1,000,000 supply is deployed first.
///         ROUND_DURATION (seconds) defaults to 1 day.
contract Deploy is Script {
    uint256 public constant TEST_TOKEN_SUPPLY = 1_000_000e18;

    function run() external returns (ReferRace race, address tokenAddress) {
        tokenAddress = vm.envOr("TOKEN_ADDRESS", address(0));
        uint256 duration = vm.envOr("ROUND_DURATION", uint256(1 days));

        vm.startBroadcast();
        if (tokenAddress == address(0)) {
            tokenAddress = address(new Token(TEST_TOKEN_SUPPLY));
        }
        race = new ReferRace(tokenAddress, duration);
        vm.stopBroadcast();
    }
}
