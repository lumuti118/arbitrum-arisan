// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;
import {ArisanCircle, IERC20} from "../src/ArisanCircle.sol";

interface VmF {
    function createSelectFork(string calldata) external returns (uint256);
    function prank(address) external;
    function store(address, bytes32, bytes32) external;
    function load(address, bytes32) external returns (bytes32);
    function warp(uint256) external;
    function envOr(string calldata, bool) external returns (bool);
    function skip(bool) external;
}
interface IERC20M is IERC20 {
    function approve(address, uint256) external returns (bool);
    function symbol() external view returns (string memory);
    function decimals() external view returns (uint8);
}

/// @notice Runs a full circle against the REAL Paxos test USDG contract on a
///         fork of Arbitrum Sepolia. Opt-in (needs network):
///         FORK=1 forge test --match-contract ForkUSDG -vv
///         Balances are set with a cheatcode on the local fork only — this is
///         integration proof, NOT a live deployment and NOT real funds.
contract ForkUSDGTest {
    VmF constant vm = VmF(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);
    address constant USDG_SEPOLIA = 0xFFC95faa3d63Cde504a05B567C600B78C0b41892;

    /// forge-std-free ERC20 deal: find the balances mapping slot by probing.
    function _deal(address to, uint256 amt) internal {
        IERC20M t = IERC20M(USDG_SEPOLIA);
        for (uint256 slot = 0; slot < 40; slot++) {
            bytes32 key = keccak256(abi.encode(to, slot));
            bytes32 old = vm.load(USDG_SEPOLIA, key);
            vm.store(USDG_SEPOLIA, key, bytes32(amt));
            if (t.balanceOf(to) == amt) return;
            vm.store(USDG_SEPOLIA, key, old);
        }
        revert("balance slot not found");
    }
    function testFullCircleOnRealTestUSDGFork() public {
        vm.skip(!vm.envOr("FORK", false));
        vm.createSelectFork("https://sepolia-rollup.arbitrum.io/rpc");
        IERC20M usdg = IERC20M(USDG_SEPOLIA);
        require(keccak256(bytes(usdg.symbol())) == keccak256("USDG"), "symbol");
        require(usdg.decimals() == 6, "decimals");
        address[] memory ms = new address[](4);
        for (uint256 i = 0; i < 4; i++) { ms[i] = address(uint160(0xD000 + i)); _deal(ms[i], 5_000e6); }
        ArisanCircle c = new ArisanCircle(USDG_SEPOLIA, ms, 50e6, 7 days, 3 days, 1 days);
        for (uint256 i = 0; i < 4; i++) {
            vm.prank(ms[i]); usdg.approve(address(c), type(uint256).max);
            vm.prank(ms[i]); c.join(keccak256(abi.encode(keccak256(abi.encode("s", i)), ms[i])));
        }
        for (uint256 i = 0; i < 4; i++) { vm.prank(ms[i]); c.reveal(keccak256(abi.encode("s", i))); }
        c.start();
        for (uint256 r = 0; r < 4; r++) {
            for (uint256 i = 0; i < 4; i++) { if (!(r == 2 && i == 0)) { vm.prank(ms[i]); c.contribute(); } }
            vm.warp(block.timestamp + 7 days + 1);
            c.payout();
        }
        require(c.phase() == ArisanCircle.Phase.Finished, "finished");
        require(c.defaults(ms[0]) == 1, "one default, covered by bond");
        for (uint256 i = 0; i < 4; i++) if (c.bond(ms[i]) > 0) { vm.prank(ms[i]); c.claimBond(); }
        require(usdg.balanceOf(address(c)) == 0, "empty at end");
    }
}
