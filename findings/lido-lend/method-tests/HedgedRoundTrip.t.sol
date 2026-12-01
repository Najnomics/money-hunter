// SPDX-License-Identifier: GPL-2.0-or-later
pragma solidity 0.8.36;

import {LiveStack} from "./LiveStack.sol";
import {console2} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {CollateralActivationConfig} from "../../src/types/CollateralActivationTypes.sol";
import {Position} from "@lido-lend/src/interfaces/IMorpho.sol";
import {SharesMathLib} from "@lido-lend/src/libraries/SharesMathLib.sol";
import {ORACLE_PRICE_SCALE} from "@lido-lend/src/libraries/ConstantsLib.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

/// @notice Hedged round trip: one actor is simultaneously the lender AND the borrower (equal long/short).
///         Every bucket of THIS actor must return to its starting value within documented rounding.
///         Any bucket that GROWS is value created from nothing.
contract HedgedRoundTrip is LiveStack {
    using SharesMathLib for uint256;

    uint256 internal price;

    function setUp() public {
        _live();
        (bool ok, bytes memory d) = ORACLE.staticcall(abi.encodeWithSignature("price()"));
        price = abi.decode(d, (uint256));
        _giveWeth(alice, 5000e18);
        vm.startPrank(alice);
        IERC20(WETH).approve(CORE, 5000e18);
        core.supply(mp, 4000e18, 0, alice, "");
        vm.stopPrank();
        _giveWstEth(bob, 20e18);
        _giveWeth(bob, 20e18);
        vm.startPrank(bob);
        IERC20(WSTETH).approve(CORE, type(uint256).max);
        IERC20(WETH).approve(CORE, type(uint256).max);
        core.supplyCollateral(mp, 20e18, bob, "");
        vm.stopPrank();
        CollateralActivationConfig memory c = _cfg();
        vm.warp(block.timestamp + c.maxActivationDelay + c.maxGuardiansQuorumDelay + 1);
    }

    function test_hedged_borrowSettleRepayWithdraw() public {
        // Bob: supply 10 WETH (long) AND borrow 10 WETH against collateral (short). Hedged.
        vm.startPrank(bob);
        (, uint256 supShares) = core.supply(mp, 10e18, 0, bob, "");
        core.borrow(mp, 10e18, 0, bob, bob);
        vm.stopPrank();
        uint256 w0 = IERC20(WETH).balanceOf(bob);
        uint256 c0 = _pos(bob).collateral;
        console2.log("start: bob weth", w0);
        console2.log("start: bob collateral", c0);

        // Bob self-settles via PERSONAL policy (his own opt-in): burn own supply shares to cancel own
        // debt, receive own collateral. Target 40% LTV: he is at ~40% now so set target just below.
        vm.startPrank(bob);
        ctl.setSettlementLtv(0.3e18);
        vm.stopPrank();
        // personal allowance from the controller's own quote (budget = bob's supply shares)
        uint256 cut = ctl.settlementFor(bob, _pos(bob).supplyShares).personal.borrowShares;
        console2.log("personal cut shares (quote)", cut);
        vm.startPrank(bob);
        (uint256 seized, uint256 canceled,, uint256 burnedSup) = core.settle(mp, cut, bob, bob, bob);
        vm.stopPrank();
        console2.log("self-settle: seized collateral", seized);
        console2.log("self-settle: debt canceled     ", canceled);
        console2.log("self-settle: supply burned     ", burnedSup);
        console2.log("after: bob weth", IERC20(WETH).balanceOf(bob));
        console2.log("after: bob collateral", _pos(bob).collateral);
        console2.log("after: bob supply shares", _pos(bob).supplyShares);
        console2.log("after: bob debt shares", _pos(bob).borrowShares);

        uint256 w1 = IERC20(WETH).balanceOf(bob);
        uint256 c1 = _pos(bob).collateral;
        // Net: weth should be >= start (he still holds the 10 borrowed), collateral = c0 - seized.
        // The test: seized collateral VALUE must not exceed canceled debt (else value from nothing).
        uint256 seizedValue = Math.mulDiv(seized, price, ORACLE_PRICE_SCALE);
        console2.log("seized collateral value (loan wei)", seizedValue);
        console2.log("value created (seizedValue - canceled)", seizedValue > canceled ? seizedValue - canceled : 0);
        assertLe(seizedValue, canceled + 2, "self-settle created value");

        // Bob unwinds: repay the remaining debt, withdraw all collateral and supply.
        vm.startPrank(bob);
        core.repay(mp, 0, _pos(bob).borrowShares, bob, "");
        core.withdrawCollateral(mp, _pos(bob).collateral, bob, bob);
        core.withdraw(mp, 0, _pos(bob).supplyShares, bob, bob);
        vm.stopPrank();
        uint256 w2 = IERC20(WETH).balanceOf(bob);
        console2.log("end: bob weth", w2);
        console2.log("end: bob wsteth", IERC20(WSTETH).balanceOf(bob));
        // Started with 20 WETH + 20 wstETH. End should be ~30 WETH (20 + 10 borrowed... he repaid via settle)
        // + 20 wstETH minus rounding. Assert no gain beyond rounding.
        assertLe(w2, w0 + 1e16, "bob gained WETH from nothing");
        assertApproxEqAbs(IERC20(WSTETH).balanceOf(bob), 20e18, 1e15, "collateral lost/gained beyond rounding");
    }
}
