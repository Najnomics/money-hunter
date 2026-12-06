// SPDX-License-Identifier: GPL-2.0-or-later
pragma solidity 0.8.36;

import {LiveStack} from "./LiveStack.sol";
import {console2} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Id, Position} from "@lido-lend/src/interfaces/IMorpho.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {CollateralActivationConfig} from "../../src/types/CollateralActivationTypes.sol";
import {IGuardianSignals} from "../../src/interfaces/IGuardianSignals.sol";
import {BlockInfoWithHash, GuardiansOpinion} from "../../src/types/GuardianSignalsTypes.sol";
import {ILidoLendMarketController} from "../../src/interfaces/ILidoLendMarketController.sol";

/// @notice 15-borrower MaxHeap + SettlementQueue randomized invariant test (500 ops)
///         + GuardianSignals T19 / T20 / P21 / suspect / flag / ban / unban live fork tests.
contract HeapAndSignals is LiveStack {
    address internal constant OWNER_FACADE = 0x85378a1073E8f338e11A97E090E47e2F0FdD3D5a;
    address internal constant GUARDIAN_SAFE = 0x1011E8a0668da8bbED925cB5A6DA5aa128C2BB5E;
    address internal constant DAO_AGENT = 0x3e40D73EB977Dc6a537aF587D48316feE66E9C8c;

    uint256 internal constant NB = 15;
    address[15] internal borrowers;
    uint256 internal rng;

    function setUp() public {
        _live();
        for (uint256 i; i < NB; ++i) {
            borrowers[i] = makeAddr(string.concat("B", vm.toString(i)));
        }
    }

    function _rand(uint256 mod) internal returns (uint256) {
        rng = uint256(keccak256(abi.encode(rng)));
        return rng % mod;
    }

    function _mature() internal {
        CollateralActivationConfig memory c = _cfg();
        vm.warp(block.timestamp + c.maxActivationDelay + c.maxGuardiansQuorumDelay + 1);
    }

    function _price() internal view returns (uint256) {
        (bool ok, bytes memory d) = ORACLE.staticcall(abi.encodeWithSignature("price()"));
        require(ok);
        return abi.decode(d, (uint256));
    }

    /// @dev Assert exact heap invariants across ALL 15 borrowers via live controller views.
    function _assertHeapInvariants() internal view {
        (address[] memory heapAddrs, uint256[] memory heapKeys) = ctl.settlementBorrowers(0, 100);
        uint256 n = heapAddrs.length;

        // 1. Binary max-heap order: parent >= left and parent >= right (0-indexed from nodeAt).
        for (uint256 i; i < n; ++i) {
            uint256 l = 2 * i + 1;
            uint256 r = 2 * i + 2;
            if (l < n) assertGe(heapKeys[i], heapKeys[l], "heap parent < left");
            if (r < n) assertGe(heapKeys[i], heapKeys[r], "heap parent < right");
        }

        // 2. Exact membership and exact key for every borrower.
        uint256 expectedCount;
        uint256 trueMaxKey;
        for (uint256 i; i < NB; ++i) {
            Position memory p = _pos(borrowers[i]);
            bool shouldBeIn = p.borrowShares > 0 && p.collateral > 0;
            uint256 expectedKey = shouldBeIn ? Math.mulDiv(uint256(p.borrowShares), 1e18, uint256(p.collateral)) : 0;

            uint256 hits;
            for (uint256 j; j < n; ++j) {
                if (heapAddrs[j] == borrowers[i]) {
                    ++hits;
                    assertEq(heapKeys[j], expectedKey, "heap key mismatch");
                }
            }
            if (shouldBeIn) {
                assertEq(hits, 1, "tracked borrower must appear once");
                ++expectedCount;
                if (expectedKey > trueMaxKey) trueMaxKey = expectedKey;
            } else {
                assertEq(hits, 0, "untracked borrower must be absent");
            }
        }
        assertEq(n, expectedCount, "heap size == tracked borrowers count");

        // 3. Root accuracy.
        (address root,) = ctl.nextSettlementBorrower(0);
        if (n == 0) {
            assertEq(root, address(0), "empty heap root == 0");
        } else {
            assertEq(root, heapAddrs[0], "nextSettlementBorrower == heap[0]");
            assertEq(heapKeys[0], trueMaxKey, "root key == true max key");
        }
    }

    function test_heap_15Borrowers_500Ops_fullInvariant() public {
        rng = 0x1337c0de;
        // Seed lender alice with 2000 WETH in core so borrows & settlements have room.
        _giveWeth(alice, 2000e18);
        vm.prank(alice);
        IERC20(WETH).approve(CORE, type(uint256).max);
        vm.prank(alice);
        core.supply(mp, 2000e18, 0, alice, "");

        // Pre-fund and approve all 15 borrowers with collateral + WETH for repays.
        for (uint256 i; i < NB; ++i) {
            _giveWstEth(borrowers[i], 200e18);
            _giveWeth(borrowers[i], 200e18);
            vm.startPrank(borrowers[i]);
            IERC20(WSTETH).approve(CORE, type(uint256).max);
            IERC20(WETH).approve(CORE, type(uint256).max);
            core.supplyCollateral(mp, 40e18, borrowers[i], "");
            ctl.setSettlementLtv(0.3e18); // opt-in so settlements also execute easily
            vm.stopPrank();
        }
        _mature();

        uint256 okOps;
        for (uint256 step; step < 500; ++step) {
            address b = borrowers[_rand(NB)];
            uint256 op = _rand(7);
            if (op == 0) {
                // Borrow random 1..15 WETH
                uint256 amt = (1 + _rand(15)) * 1e18;
                vm.prank(b);
                try core.borrow(mp, amt, 0, b, b) {
                    ++okOps;
                } catch {}
            } else if (op == 1) {
                // Partial repay 1..10 WETH
                uint256 sh = _pos(b).borrowShares;
                if (sh > 2) {
                    uint256 cut = 1 + _rand(sh / 2);
                    vm.prank(b);
                    try core.repay(mp, 0, cut, b, "") {
                        ++okOps;
                    } catch {}
                }
            } else if (op == 2) {
                // Full repay (tests remove() from arbitrary heap slot!)
                uint256 sh = _pos(b).borrowShares;
                if (sh > 0) {
                    vm.prank(b);
                    try core.repay(mp, 0, sh, b, "") {
                        ++okOps;
                    } catch {}
                }
            } else if (op == 3) {
                // Supply more collateral (lowers key -> siftDown!)
                uint256 amt = (10 + _rand(20)) * 1e18;
                vm.prank(b);
                try core.supplyCollateral(mp, amt, b, "") {
                    ++okOps;
                } catch {}
            } else if (op == 4) {
                // Withdraw collateral (raises key -> siftUp!)
                uint256 amt = (1 + _rand(5)) * 1e18;
                vm.prank(b);
                try core.withdrawCollateral(mp, amt, b, b) {
                    ++okOps;
                } catch {}
            } else if (op == 5) {
                // Personal settle cut by alice
                uint256 cutSh = ctl.settlementFor(b, 0).personal.borrowShares;
                if (cutSh > 0) {
                    uint256 useSh = _rand(2) == 0 ? cutSh : (1 + _rand(cutSh));
                    vm.prank(alice);
                    try core.settle(mp, useSh, alice, b, alice) {
                        ++okOps;
                    } catch {}
                }
            } else {
                // Warp small time (1h) + mature
                vm.warp(block.timestamp + 1 hours);
            }
            _assertHeapInvariants();
        }
        console2.log("500-step heap fuzz okOps", okOps);
        assertGt(okOps, 200, "meaningful heap mutation count");
    }

    /// @dev T19: GuardianSignals delegate/guardian collision checks & replaceGuardian delegate promotion.
    function test_signals_T19_delegateGuardianOrdering() public {
        IGuardianSignals gs = IGuardianSignals(GUARDIANS);
        address g2 = makeAddr("g2");
        address d2 = makeAddr("d2");
        address liveDel = gs.getDelegate(GUARDIAN_SAFE);
        assertTrue(liveDel != address(0), "live delegate exists");

        // Adding live delegate as a guardian must revert AccountIsDelegate.
        vm.prank(OWNER_FACADE);
        vm.expectRevert();
        gs.addGuardian(liveDel);

        // Add g2, appoint d2 as g2's delegate.
        vm.prank(OWNER_FACADE);
        gs.addGuardian(g2);
        vm.prank(g2);
        gs.setDelegate(d2);

        // Live guardian cannot set g2 (a guardian) or d2 (another guardian's delegate) as its delegate.
        vm.prank(GUARDIAN_SAFE);
        vm.expectRevert();
        gs.setDelegate(g2);
        vm.prank(GUARDIAN_SAFE);
        vm.expectRevert();
        gs.setDelegate(d2);

        // replaceGuardian(g2, d2) promotes g2's own delegate cleanly because _removeGuardian clears _delegates[g2] first.
        vm.prank(OWNER_FACADE);
        gs.replaceGuardian(g2, d2);
        assertTrue(gs.isGuardian(d2), "d2 promoted to guardian");
        assertFalse(gs.isGuardian(g2), "g2 removed");
        assertEq(gs.getDelegate(d2), address(0), "d2 starts with no delegate");
    }

    /// @dev T20: Heartbeat crossing quorum frontier + quorum lowering + permissionless syncQuorumFrontier + 256-block lookback.
    function test_signals_T20_heartbeatAndSyncQuorumFrontier() public {
        IGuardianSignals gs = IGuardianSignals(GUARDIANS);
        address g2 = makeAddr("g2");
        address g3 = makeAddr("g3");

        vm.startPrank(OWNER_FACADE);
        gs.addGuardian(g2);
        gs.addGuardian(g3);
        gs.setQuorum(2);
        vm.stopPrank();

        uint40 f0 = gs.getQuorumFrontier();
        // Roll forward 5 blocks and send heartbeats using real blockhash(block.number - 1).
        vm.roll(block.number + 5);
        vm.warp(block.timestamp + 60);
        uint40 bNum = uint40(block.number - 1);
        bytes32 bHash = blockhash(bNum);
        uint40 t1 = uint40(block.timestamp - 12);

        // g2 heartbeats t1 (> f0): only 1 of 3 above f0, quorum is 2 -> frontier stays f0.
        vm.prank(g2);
        gs.heartbeat(g2, BlockInfoWithHash({hash: bHash, number: bNum, timestamp: t1}), hex"");
        assertEq(gs.getQuorumFrontier(), f0, "1 above frontier < quorum 2");

        // g3 heartbeats t1 - 5 (> f0): now 2 of 3 above f0 -> frontier advances to t1 - 5!
        vm.prank(g3);
        gs.heartbeat(g3, BlockInfoWithHash({hash: bHash, number: bNum, timestamp: t1 - 5}), hex"");
        assertEq(gs.getQuorumFrontier(), t1 - 5, "frontier advanced to quorum-th largest");

        // Lower quorum to 1: frontier does not move until permissionless syncQuorumFrontier() is called.
        vm.prank(OWNER_FACADE);
        gs.setQuorum(1);
        assertEq(gs.getQuorumFrontier(), t1 - 5, "quorum lower alone doesn't move frontier");
        vm.prank(mallory);
        gs.syncQuorumFrontier();
        assertEq(gs.getQuorumFrontier(), t1, "permissionless sync advances to highest");

        // 256-block lookback edge: roll > 256 blocks past bNum -> blockhash(bNum) == 0 -> must revert.
        vm.roll(block.number + 260);
        vm.warp(block.timestamp + 3600);
        vm.prank(g2);
        vm.expectRevert();
        gs.heartbeat(g2, BlockInfoWithHash({hash: bHash, number: bNum, timestamp: t1 + 1}), hex"");
    }

    /// @dev P21: prune removes ex-guardian flag (lapsing derived ban) vs unflag latching ban + suspect surcharge.
    function test_signals_P21_pruneAndSuspectActivationInteraction() public {
        IGuardianSignals gs = IGuardianSignals(GUARDIANS);
        Id id = Id.wrap(MARKET_ID);
        address g2 = makeAddr("g2");
        address victim = makeAddr("victim");
        address victim2 = makeAddr("victim2");

        vm.startPrank(OWNER_FACADE);
        gs.addGuardian(g2);
        gs.setQuorum(2);
        vm.stopPrank();

        // g2 flags victim and victim2 (1 strike < quorum 2 -> not banned).
        address[] memory one = new address[](1);
        one[0] = victim;
        vm.prank(g2);
        gs.flag(id, g2, one);
        one[0] = victim2;
        vm.prank(g2);
        gs.flag(id, g2, one);
        assertFalse(gs.isBanned(id, victim));

        // Lower quorum to 1 -> BOTH become derived-banned (signal.banned still false).
        vm.prank(OWNER_FACADE);
        gs.setQuorum(1);
        assertTrue(gs.isBanned(id, victim), "victim derived-banned");
        assertTrue(gs.isBanned(id, victim2), "victim2 derived-banned");

        // On victim2: g2 calls unflag -> MUST latch ban before removing flag!
        one[0] = victim2;
        vm.prank(g2);
        gs.unflag(id, g2, one);
        assertTrue(gs.isBanned(id, victim2), "unflag must latch derived ban");

        // Remove g2 -> permissionless prune on victim removes ex-guardian's flag and lapses unlatched derived ban.
        vm.prank(OWNER_FACADE);
        gs.removeGuardian(g2);
        vm.prank(mallory);
        gs.prune(id, victim);
        assertFalse(gs.isBanned(id, victim), "pruning ex-guardian lapses unlatched derived ban");

        // Pruning victim2 does NOT unban because ban was latched!
        vm.prank(mallory);
        gs.prune(id, victim2);
        assertTrue(gs.isBanned(id, victim2), "prune never clears latched ban");

        // Suspect surcharge interacts cleanly with live CollateralActivationLib unlockTime.
        _giveWstEth(bob, 20e18);
        vm.prank(bob);
        IERC20(WSTETH).approve(CORE, type(uint256).max);
        vm.prank(bob);
        core.supplyCollateral(mp, 20e18, bob, "");
        uint256 u0 = ctl.positionOf(bob).unlockTime;

        one[0] = bob;
        vm.prank(GUARDIAN_SAFE);
        gs.suspect(id, GUARDIAN_SAFE, one);
        uint256 u1 = ctl.positionOf(bob).unlockTime;
        assertEq(u1 - u0, _cfg().delayPerSuspect, "suspect adds exact delayPerSuspect");

        vm.prank(GUARDIAN_SAFE);
        gs.unsuspect(id, GUARDIAN_SAFE, one);
        assertEq(ctl.positionOf(bob).unlockTime, u0, "unsuspect restores exact unlockTime");
    }
}
