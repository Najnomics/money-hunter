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

/// @notice Construct the EXACT M-6 state on the deployed market: a root whose collateral value rounds
///         to 0 loan-wei while its debt rounds to >= 1. Path: dust debt + dust collateral, then let
///         INTEREST (a value that changes with time, not a transaction) push debt above collateral value.
///         Then test the accepted mitigation (repay) and whether every lender's settlement is blocked.
contract M6Exact is LiveStack {
    using SharesMathLib for uint256;

    uint256 internal price;

    function setUp() public {
        _live();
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

    function test_M6_exactState_viaInterest() public {
        _post(bob, 10e18);
        _mature();
        vm.startPrank(bob);
        core.borrow(mp, 5e18, 0, bob, bob);
        vm.stopPrank();
        // Drive debt down to a few shares and collateral down to the health limit.
        vm.startPrank(bob);
        core.repay(mp, 0, _pos(bob).borrowShares - 2, bob, ""); // 2 borrow shares left
        vm.stopPrank();
        (,, uint256 ba, uint256 bs,) = _mkt();
        uint256 debtWei = uint256(2).toAssetsUp(ba, bs);
        console2.log("debt wei with 2 shares", debtWei);
        // Max withdrawable collateral: active*price*lltv >= debtWei
        uint256 maxColl = Math.mulDiv(Math.mulDiv(debtWei, 1e18, mp.lltv), ORACLE_PRICE_SCALE, price);
        console2.log("min collateral to keep health (wei wstETH)", maxColl);
        uint256 coll = _pos(bob).collateral;
        vm.startPrank(bob);
        try core.withdrawCollateral(mp, coll - maxColl - 1, bob, bob) {
            console2.log("withdrew to health limit; collateral now", _pos(bob).collateral);
        } catch {
            console2.log("withdraw reverted");
        }
        vm.stopPrank();
        uint256 c = _pos(bob).collateral;
        console2.log("collateral value (loan wei)", Math.mulDiv(c, price, ORACLE_PRICE_SCALE));
        console2.log("hasBadDebt", ctl.hasBadDebt() ? 1 : 0);

        // Let time pass: interest grows the debt; collateral fixed. Eventually debt > collateral value.
        vm.warp(block.timestamp + 365 days);
        vm.prank(mallory);
        core.accrueInterest(mp);
        (,, ba, bs,) = _mkt();
        uint256 debtNow = uint256(_pos(bob).borrowShares).toAssetsUp(ba, bs);
        uint256 cvNow = Math.mulDiv(_pos(bob).collateral, price, ORACLE_PRICE_SCALE);
        console2.log("after 1y: debt (up)", debtNow);
        console2.log("after 1y: coll value", cvNow);
        console2.log("hasBadDebt after interest", ctl.hasBadDebt() ? 1 : 0);

        // The mitigation: unrelated repay
        _giveWeth(mallory, 1e18);
        vm.startPrank(mallory);
        IERC20(WETH).approve(CORE, type(uint256).max);
        try core.repay(mp, 0, _pos(bob).borrowShares, bob, "") {
            console2.log("MITIGATION OK: unrelated repay cleared the root");
        } catch {
            console2.log("MITIGATION BROKEN: repay reverted");
        }
        vm.stopPrank();
        console2.log("hasBadDebt after", ctl.hasBadDebt() ? 1 : 0);
    }
}
