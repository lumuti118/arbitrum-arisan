// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;
import {ArisanCircle} from "../src/ArisanCircle.sol";

interface VmD {
    function envAddress(string calldata) external returns (address);
    function envOr(string calldata, address) external returns (address);
    function startBroadcast() external;
    function stopBroadcast() external;
}

/// @notice Arbitrum Sepolia deploy, ready to run the moment the deployer has
///         testnet gas. Defaults to the real Paxos test USDG.
///         TOKEN=0xFFC9... MEMBER1=0x.. MEMBER2=0x.. MEMBER3=0x.. \
///         forge script script/Deploy.s.sol --rpc-url https://sepolia-rollup.arbitrum.io/rpc \
///           --broadcast --account <your-testnet-account>
///         No key is ever read from this repo.
contract Deploy {
    VmD constant vm = VmD(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);
    function run() external returns (ArisanCircle c) {
        address token = vm.envOr("TOKEN", 0xFFC95faa3d63Cde504a05B567C600B78C0b41892);
        address[] memory ms = new address[](3);
        ms[0] = vm.envAddress("MEMBER1");
        ms[1] = vm.envAddress("MEMBER2");
        ms[2] = vm.envAddress("MEMBER3");
        vm.startBroadcast();
        c = new ArisanCircle(token, ms, 100e6, 7 days, 3 days, 1 days);
        vm.stopBroadcast();
    }
}
