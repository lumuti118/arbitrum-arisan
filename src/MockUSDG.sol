// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @notice LOCAL TEST TOKEN ONLY. This is NOT Paxos USDG and must never be
///         presented as USDG. Real addresses (verified 17 Dec 2026):
///         Arbitrum Sepolia test USDG 0xFFC95faa3d63Cde504a05B567C600B78C0b41892
///         Arbitrum One USDG          0x004B506865409877C9fA29bfb1ebA929984B9bbC
///         ArisanCircle takes the token address in its constructor, so going
///         live is an address change, not a code change.
contract MockUSDG {
    string public constant name = "Demo Dollar (not USDG)";
    string public constant symbol = "dUSDG";
    uint8 public constant decimals = 6;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    event Transfer(address indexed f, address indexed t, uint256 v);
    event Approval(address indexed o, address indexed s, uint256 v);

    function mint(address to, uint256 v) external { balanceOf[to] += v; totalSupply += v; emit Transfer(address(0), to, v); }
    function approve(address s, uint256 v) external returns (bool) { allowance[msg.sender][s] = v; emit Approval(msg.sender, s, v); return true; }
    function transfer(address t, uint256 v) public virtual returns (bool) { _move(msg.sender, t, v); return true; }
    function transferFrom(address f, address t, uint256 v) external returns (bool) {
        uint256 a = allowance[f][msg.sender];
        require(a >= v, "allowance");
        if (a != type(uint256).max) allowance[f][msg.sender] = a - v;
        _move(f, t, v);
        return true;
    }
    function _move(address f, address t, uint256 v) internal {
        require(balanceOf[f] >= v, "balance");
        balanceOf[f] -= v; balanceOf[t] += v; emit Transfer(f, t, v);
    }
}
