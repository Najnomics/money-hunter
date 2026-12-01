// SPDX-License-Identifier: GPL-2.0-or-later
pragma solidity 0.8.36;

import {LiveStack} from "./LiveStack.sol";
import {console2} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {CollateralActivationConfig} from "../../src/types/CollateralActivationTypes.sol";
import {Position} from "@lido-lend/src/interfaces/IMorpho.sol";
import {SettlementSlice} from "../../src/types/SettlementTypes.sol";
import {SharesMathLib} from "@lido-lend/src/libraries/SharesMathLib.sol";
import {ORACLE_PRICE_SCALE} from "@lido-lend/src/libraries/ConstantsLib.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

/// @notice Re-test acknowledged M-6 ("zero-value root blocks all settlement") and its ACCEPTED mitigation
///         ("any funded account can clear the root through repay"). Is the cleanup always executable?
///         Also re-test the M-1 fix (quote reports no-cut instead of reverting) on the deployed bytecode.
contract M6Retest is LiveStack {
    using SharesMathLib for uint256;

    address internal carol; // second honest borrower
    uint256 internal price;

    function setUp() public {
        _live();
        carol = makeAddr("carol");
        (bool ok, bytes memory d) = ORACLE.staticcall(abi.encodeWithSignature("price()"));
        price = abi.decode(d, (uint256));
        _giveWeth(alice, 5000e18);
        vm.startPrank(alice);
        IERC20(WETH).approve(CORE, 5000e18);
        IERC20(WETH).approve(VAULT, type(uint256).max);
        core.supply(mp, 4000e18, 0, alice, "");
        vm.stopPrank();
    }

    function _post(address who, uint256 wst) internal {
        _giveWstEth(who, wst);
        vm.startPrank(who);
        IERC20(WSTETH).approve(CORE, type(uint256).max);
        IERC20(WETH).approve(CORE, type(uint256).max);
        core.supplyCollateral(mp, wst, who, "");
        vm.stopPrank();
    }

    function _mature() internal {
        CollateralActivationConfig memory c = _cfg();
        vm.warp(block.timestamp + c.maxActivationDelay + c.maxGuardiansQuorumDelay + 1);
    }

    /// @dev M-1 fix re-test on deployed bytecode: price > 1e36, root with 1-2 wei of debt. The audit's
    ///      original PoC expected revert("settlement slice too small"). Expectation now: NO revert.
    function test_M1_dustRoot_fallbackExitDoesNotRevert() public {
        // dave is a vault lender
        address dave = makeAddr("dave");
        _giveWeth(dave, 100e18);
        vm.startPrank(dave);
        IERC20(WETH).approve(VAULT, type(uint256).max);
        vault.deposit(100e18, dave);
        vm.stopPrank();
        // bob borrows most of it
        _post(bob, 100e18);
        _mature();
        vm.startPrank(bob);
        core.borrow(mp, 95e18, 0, bob, bob);
        core.repay(mp, 95e18 - 1, 0, bob, ""); // 1 wei residual
        vm.stopPrank();
        (address root,) = ctl.nextSettlementBorrower(0);
        console2.log("root is bob (dust)?", root == bob ? 1 : 0);
        console2.log("bob debt shares", _pos(bob).borrowShares);
        console2.log("hasBadDebt", ctl.hasBadDebt() ? 1 : 0);

        vm.startPrank(dave);
        try vault.fallbackExit(vault.balanceOf(dave), dave, dave, 0) returns (uint256 burned, uint256 loan, uint256, uint256) {
            console2.log("M1: fallbackExit OK, burned", burned);
            console2.log("M1: loan assets", loan);
        } catch {
            console2.log("M1: fallbackExit REVERTED (fix incomplete)");
            assertTrue(false, "M-1 fix not effective on deployed bytecode");
        }
        vm.stopPrank();
    }

    /// @dev M-6 + broken mitigation? A sub-wei-collateral-value root (collateral value rounds to 0 loan wei
    ///      while debt rounds to 1). hasBadDebt = true (ceil(debt)=1 > floor(collValue)=0). Mitigation: repay.
    ///      Test: (a) is every lender's settlement blocked? (b) can an unrelated account repay it?
    function test_M6_zeroValueRoot_cleanupReachable() public {
        _post(bob, 10e18);
        _mature();
        vm.startPrank(bob);
        core.borrow(mp, 5e18, 0, bob, bob);
        vm.stopPrank();
        // bob repays down to a tiny residual, then Withdraws nearly all collateral so its value < 1 wei
        vm.startPrank(bob);
        core.repay(mp, 5e18 - 3, 0, bob, ""); // residual debt ~3 wei
        vm.stopPrank();
        // Withdraw all but ~1 wei of collateral value: allowed only if debt<=0... debt is 3 wei; active must cover
        // at LLTV: needs active*price*lltv >= 3 -> active >= 3 wei of wstETH. Withdraw down to 3 wei collateral.
        uint256 coll = _pos(bob).collateral;
        vm.startPrank(bob);
        try core.withdrawCollateral(mp, coll - 3, bob, bob) {
            console2.log("bob withdrew down to 3 wei collateral");
        } catch {
            console2.log("withdraw to dust reverted");
        }
        vm.stopPrank();
        console2.log("bob collateral", _pos(bob).collateral);
        console2.log("bob debt shares", _pos(bob).borrowShares);
        (address root,) = ctl.nextSettlementBorrower(0);
        console2.log("root is bob?", root == bob ? 1 : 0);
        console2.log("hasBadDebt (rounded verdict)", ctl.hasBadDebt() ? 1 : 0);

        // (a) carol is a normal borrower; alice tries to settle carol -> expect SettlementBadDebt
        _post(carol, 50e18);
        _mature();
        vm.startPrank(carol);
        core.borrow(mp, 40e18, 0, carol, carol);
        ctl.setSettlementLtv(0.5e18);
        vm.stopPrank();
        vm.startPrank(alice);
        try core.settle(mp, ctl.settlementFor(carol, 0).personal.borrowShares, alice, carol, alice) {
            console2.log("settle carol: OK (not blocked)");
        } catch {
            console2.log("settle carol: BLOCKED by dust root");
        }
        vm.stopPrank();

        // (b) mitigation: mallory (unrelated) repays bob's dust. Exact shares.
        _giveWeth(mallory, 1e18);
        vm.startPrank(mallory);
        IERC20(WETH).approve(CORE, type(uint256).max);
        try core.repay(mp, 0, _pos(bob).borrowShares, bob, "") {
            console2.log("cleanup repay by unrelated account: OK");
        } catch {
            console2.log("cleanup repay REVERTED (mitigation broken)");
            assertTrue(false, "M-6 mitigation unreachable");
        }
        vm.stopPrank();
        console2.log("hasBadDebt after cleanup", ctl.hasBadDebt() ? 1 : 0);
    }
}
