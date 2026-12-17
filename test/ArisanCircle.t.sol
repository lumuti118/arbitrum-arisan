// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ArisanCircle} from "../src/ArisanCircle.sol";
import {MockUSDG} from "../src/MockUSDG.sol";

interface Vm {
    function warp(uint256) external;
    function prank(address) external;
    function expectRevert() external;
    function expectRevert(bytes calldata) external;
}

/// @notice Minimal cheatcode harness so the suite runs with plain `forge test`
///         and no external dependencies to install.
contract ArisanCircleTest {
    Vm constant vm = Vm(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);
    MockUSDG token;
    ArisanCircle c;
    address org = address(0xA11CE);
    address[5] m;
    uint256 constant AMT = 100e6; // 100 dUSDG, 6 decimals like USDG
    uint256 constant DAY = 1 days;

    function setUp() public {
        token = new MockUSDG();
        address[] memory ms = new address[](5);
        for (uint256 i = 0; i < 5; i++) {
            m[i] = address(uint160(0xB000 + i));
            ms[i] = m[i];
            token.mint(m[i], 10_000e6);
        }
        vm.prank(org);
        c = new ArisanCircle(address(token), ms, AMT, 7 * DAY, 3 * DAY, 1 * DAY);
        for (uint256 i = 0; i < 5; i++) {
            vm.prank(m[i]);
            token.approve(address(c), type(uint256).max);
        }
    }

    // ---- helpers ----
    function _secret(uint256 i) internal pure returns (bytes32) { return keccak256(abi.encode("secret", i)); }
    function _joinAll() internal {
        for (uint256 i = 0; i < 5; i++) {
            vm.prank(m[i]);
            c.join(keccak256(abi.encode(_secret(i), m[i])));
        }
    }
    function _startAll() internal {
        _joinAll();
        for (uint256 i = 0; i < 5; i++) { vm.prank(m[i]); c.reveal(_secret(i)); }
        c.start();
    }
    function _contributeAllExcept(int256 skip) internal {
        for (uint256 i = 0; i < 5; i++) {
            if (int256(i) == skip) continue;
            vm.prank(m[i]); c.contribute();
        }
    }
    function _eq(uint256 a, uint256 b, string memory w) internal pure { require(a == b, w); }
    function _idx(address a) internal view returns (uint256) {
        for (uint256 i = 0; i < 5; i++) if (m[i] == a) return i;
        revert("?");
    }

    // ---- happy path ----
    function testFullCircleEveryonePaidExactlyOnce() public {
        _startAll();
        address[] memory order = c.getPayoutOrder();
        _eq(order.length, 5, "order len");
        for (uint256 i = 0; i < 5; i++)
            for (uint256 j = i + 1; j < 5; j++) require(order[i] != order[j], "dup in order");
        for (uint256 r = 0; r < 5; r++) {
            uint256 before = token.balanceOf(order[r]);
            _contributeAllExcept(-1);
            c.payout(); // permissionless: called by this test contract, a stranger
            // recipient paid own 100 in, received 500
            _eq(token.balanceOf(order[r]), before - AMT + 5 * AMT, "pot");
        }
        require(c.phase() == ArisanCircle.Phase.Finished, "finished");
        for (uint256 i = 0; i < 5; i++) {
            vm.prank(m[i]); c.claimBond();
            _eq(token.balanceOf(m[i]), 10_000e6, "net zero over full circle");
        }
        _eq(token.balanceOf(address(c)), 0, "contract empty");
    }

    function testOrderIsDeterministicFromSeedAndNotInputOrderDependentOnOrganizer() public {
        _startAll();
        bytes32 seed = c.shuffleSeed();
        address[] memory order = c.getPayoutOrder();
        address[] memory expect = c.getMembers();
        for (uint256 i = expect.length - 1; i > 0; i--) {
            uint256 j = uint256(keccak256(abi.encode(seed, i))) % (i + 1);
            (expect[i], expect[j]) = (expect[j], expect[i]);
        }
        for (uint256 i = 0; i < 5; i++) require(order[i] == expect[i], "recomputable");
    }

    function testRefusingToRevealCannotStall() public {
        _joinAll();
        vm.prank(m[0]); c.reveal(_secret(0));
        vm.expectRevert(); c.start(); // reveal window still open
        vm.warp(block.timestamp + 1 * DAY + 1);
        c.start();
        require(c.phase() == ArisanCircle.Phase.Active, "active");
    }

    function testWrongSecretReverts() public {
        _joinAll();
        vm.prank(m[0]); vm.expectRevert(); c.reveal(_secret(1));
    }

    // ---- defaults, including the honest limit ----
    function testOneDefaultCoveredInFullByBond() public {
        _startAll();
        address recip = c.recipientOf(0);
        uint256 defaulter = (_idx(recip) + 1) % 5;
        _contributeAllExcept(int256(defaulter));
        uint256 before = token.balanceOf(recip);
        vm.warp(block.timestamp + 7 * DAY + 1);
        c.payout();
        _eq(token.balanceOf(recip), before + 5 * AMT, "full pot despite default");
        _eq(c.bond(m[defaulter]), 0, "bond spent");
        _eq(c.defaults(m[defaulter]), 1, "marked");
    }

    function testRepeatedDefaultIsNOTFullyCovered() public {
        // The stated v0 limit, proven rather than hidden: one bond = one round.
        _startAll();
        uint256 defaulter = 0;
        for (uint256 r = 0; r < 2; r++) {
            address recip = c.recipientOf(r);
            _contributeAllExcept(int256(defaulter));
            uint256 before = token.balanceOf(recip);
            vm.warp(block.timestamp + 7 * DAY + 1);
            c.payout();
            uint256 got = token.balanceOf(recip) - before;
            if (r == 0) _eq(got, 5 * AMT, "round1 full");
            else _eq(got, 4 * AMT, "round2 short by one contribution");
        }
        _eq(c.defaults(m[defaulter]), 2, "two defaults on record");
    }

    function testGhostAfterReceivingPotStillPaysFromBondOnce() public {
        _startAll();
        address first = c.recipientOf(0);
        _contributeAllExcept(-1); c.payout(); // first takes 500
        address second = c.recipientOf(1);
        _contributeAllExcept(int256(_idx(first))); // then ghosts
        uint256 before = token.balanceOf(second);
        vm.warp(block.timestamp + 7 * DAY + 1);
        c.payout();
        _eq(token.balanceOf(second), before + 5 * AMT, "bond covered the ghost");
    }

    // ---- attacks / abuse ----
    function testOrganizerHasNoPowers() public {
        _startAll();
        _contributeAllExcept(-1);
        // organizer is not a member here and has no withdraw/pause/reorder function;
        // the only things they can call are the permissionless ones anyone can.
        vm.prank(org); vm.expectRevert(); c.contribute();
        vm.prank(org); vm.expectRevert(); c.claimBond();
        uint256 orgBefore = token.balanceOf(org);
        vm.prank(org); c.payout(); // pays the scheduled recipient, not the organizer
        _eq(token.balanceOf(org), orgBefore, "organizer got nothing");
    }

    function testDoubleContributionReverts() public {
        _startAll();
        vm.prank(m[0]); c.contribute();
        vm.prank(m[0]); vm.expectRevert(); c.contribute();
    }

    function testNonMemberCannotJoinOrContribute() public {
        address x = address(0xDEAD);
        token.mint(x, 1000e6);
        vm.prank(x); token.approve(address(c), type(uint256).max);
        vm.prank(x); vm.expectRevert(); c.join(bytes32(uint256(1)));
        _startAll();
        vm.prank(x); vm.expectRevert(); c.contribute();
    }

    function testEarlyPayoutReverts() public {
        _startAll();
        _contributeAllExcept(0);
        vm.expectRevert(); c.payout(); // 4/5 in, deadline not reached
    }

    function testDoublePayoutImpossible() public {
        _startAll();
        _contributeAllExcept(-1); c.payout();
        vm.expectRevert(); c.payout(); // new round, nothing contributed, not due
    }

    function testDoubleBondClaimReverts() public {
        _startAll();
        for (uint256 r = 0; r < 5; r++) { _contributeAllExcept(-1); c.payout(); }
        vm.prank(m[0]); c.claimBond();
        vm.prank(m[0]); vm.expectRevert(); c.claimBond();
    }

    function testBondLockedWhileActive() public {
        _startAll();
        vm.prank(m[0]); vm.expectRevert(); c.claimBond();
    }

    function testJoinTwiceReverts() public {
        vm.prank(m[0]); c.join(keccak256(abi.encode(_secret(0), m[0])));
        vm.prank(m[0]); vm.expectRevert(); c.join(keccak256(abi.encode(_secret(0), m[0])));
    }

    function testUnfilledCircleCancelsAndRefunds() public {
        vm.prank(m[0]); c.join(keccak256(abi.encode(_secret(0), m[0])));
        vm.expectRevert(); c.cancelUnfilled();
        vm.warp(block.timestamp + 3 * DAY + 1);
        c.cancelUnfilled();
        vm.prank(m[0]); c.claimBond();
        _eq(token.balanceOf(m[0]), 10_000e6, "refunded in full");
    }

    function testLateJoinReverts() public {
        vm.warp(block.timestamp + 3 * DAY + 1);
        vm.prank(m[0]); vm.expectRevert(); c.join(keccak256(abi.encode(_secret(0), m[0])));
    }

    function testConstructorGuards() public {
        address[] memory two = new address[](2); two[0] = m[0]; two[1] = m[1];
        vm.expectRevert(); new ArisanCircle(address(token), two, AMT, DAY, DAY, DAY);
        address[] memory dup = new address[](3); dup[0] = m[0]; dup[1] = m[0]; dup[2] = m[1];
        vm.expectRevert(); new ArisanCircle(address(token), dup, AMT, DAY, DAY, DAY);
        address[] memory ok = new address[](3); ok[0] = m[0]; ok[1] = m[1]; ok[2] = m[2];
        vm.expectRevert(); new ArisanCircle(address(0), ok, AMT, DAY, DAY, DAY);
        vm.expectRevert(); new ArisanCircle(address(token), ok, 0, DAY, DAY, DAY);
    }

    function testReentrantTokenCannotDoublePay() public {
        EvilToken evil = new EvilToken();
        address[] memory ms = new address[](3);
        for (uint256 i = 0; i < 3; i++) { ms[i] = m[i]; evil.mint(m[i], 10_000e6); }
        ArisanCircle e = new ArisanCircle(address(evil), ms, AMT, 7 * DAY, 3 * DAY, 1 * DAY);
        evil.setTarget(e);
        for (uint256 i = 0; i < 3; i++) {
            vm.prank(m[i]); evil.approve(address(e), type(uint256).max);
            vm.prank(m[i]); e.join(keccak256(abi.encode(_secret(i), m[i])));
        }
        for (uint256 i = 0; i < 3; i++) { vm.prank(m[i]); e.reveal(_secret(i)); }
        e.start();
        for (uint256 i = 0; i < 3; i++) { vm.prank(m[i]); e.contribute(); }
        evil.arm();
        address recip = e.recipientOf(0);
        uint256 before = evil.balanceOf(recip);
        e.payout(); // token tries to re-enter payout() during transfer
        require(evil.reentryFailed(), "reentry blocked");
        _eq(evil.balanceOf(recip), before + 3 * AMT, "paid once");
    }

    function testFuzzCircleConservesFunds(uint8 n_, uint96 amt_) public {
        uint256 n = 3 + (uint256(n_) % 10);
        uint256 amt = 1e6 + (uint256(amt_) % 1000e6);
        MockUSDG t = new MockUSDG();
        address[] memory ms = new address[](n);
        for (uint256 i = 0; i < n; i++) { ms[i] = address(uint160(0xC000 + i)); t.mint(ms[i], amt * (n + 2)); }
        ArisanCircle k = new ArisanCircle(address(t), ms, amt, DAY, DAY, DAY);
        for (uint256 i = 0; i < n; i++) {
            vm.prank(ms[i]); t.approve(address(k), type(uint256).max);
            vm.prank(ms[i]); k.join(keccak256(abi.encode(_secret(i), ms[i])));
        }
        for (uint256 i = 0; i < n; i++) { vm.prank(ms[i]); k.reveal(_secret(i)); }
        k.start();
        for (uint256 r = 0; r < n; r++) {
            for (uint256 i = 0; i < n; i++) { if (i != r % n || r % 2 == 0) { vm.prank(ms[i]); k.contribute(); } }
            vm.warp(block.timestamp + DAY + 1);
            k.payout();
        }
        for (uint256 i = 0; i < n; i++) { if (k.bond(ms[i]) > 0) { vm.prank(ms[i]); k.claimBond(); } }
        _eq(t.balanceOf(address(k)), 0, "no funds stranded or created");
    }
}

contract EvilToken is MockUSDG {
    ArisanCircle public target;
    bool public armed;
    bool public reentryFailed;
    function setTarget(ArisanCircle t) external { target = t; }
    function arm() external { armed = true; }
    function transfer(address t, uint256 v) public override returns (bool) {
        if (armed) {
            armed = false;
            try target.payout() { } catch { reentryFailed = true; }
        }
        return super.transfer(t, v);
    }
}
