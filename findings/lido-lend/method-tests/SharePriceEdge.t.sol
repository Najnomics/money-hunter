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

/// @notice Push-to-the-edge: can an attacker MANUFACTURE an expensive borrow share
///         (totalBorrowAssets == 0, totalBorrowShares > 0) so that a later asset-borrow's
///         recomputed debt exceeds the controller's capacity check by more than rounding?
contract SharePriceEdge is LiveStack {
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
        _giveWstEth(bob, 12e18);
        _giveWeth(bob, 100e18);
        vm.startPrank(bob);
        IERC20(WSTETH).approve(CORE, type(uint256).max);
        IERC20(WETH).approve(CORE, type(uint256).max);
        core.supplyCollateral(mp, 10e18, bob, "");
        vm.stopPrank();
        CollateralActivationConfig memory c = _cfg();
        vm.warp(block.timestamp + c.maxActivationDelay + c.maxGuardiansQuorumDelay + 1);
    }

    function _cap() internal view returns (uint256) {
        return Math.mulDiv(Math.mulDiv(_pos(bob).collateral, price, ORACLE_PRICE_SCALE), mp.lltv, 1e18);
    }

    /// @dev Step 1: borrow in SHARES, not assets: the controller's guard allows shares resolving to >0 assets.
    ///      Then repay in exact shares minus one, leaving 1 share. Can the remaining 1 share be made expensive?
    function test_E2_manufactureExpensiveShare() public {
        vm.startPrank(bob);
        // borrow ~12 WETH in shares
        (, uint256 sh) = core.borrow(mp, 0, 12e24, bob, bob); // shares: ~12e24 at 1e6 shares/wei
        console2.log("borrowed shares", sh);
        // repay all but 1 share (exact shares) -> totalBorrowShares = 1 + 1e6 virtual
        core.repay(mp, 0, sh - 1, bob, "");
        vm.stopPrank();

        (,, uint256 ba, uint256 bs,) = _mkt();
        console2.log("totalBorrowAssets", ba);
        console2.log("totalBorrowShares", bs);
        uint256 oneShareWei = uint256(1).toAssetsDown(ba, bs);
        console2.log("value of 1 borrow share (wei)", oneShareWei);
        console2.log("bob remaining shares", _pos(bob).borrowShares);
    }

    /// @dev The real edge: stranded shares with assets == 0. Borrow 1 wei's worth of shares, repay 1 wei
    ///      (rounds up the share burn), see whether shares remain with assets 0.
    function test_E2b_strandedShares_zeroAssets() public {
        vm.startPrank(bob);
        (uint256 a, uint256 sh) = core.borrow(mp, 1, 0, bob, bob);
        console2.log("borrowed 1 wei -> shares", sh);
        // repay 1 wei asset
        (uint256 paid, uint256 burned) = core.repay(mp, 1, 0, bob, "");
        vm.stopPrank();
        (,, uint256 ba, uint256 bs,) = _mkt();
        console2.log("repaid assets", paid);
        console2.log("burned shares", burned);
        console2.log("totalBorrowAssets", ba);
        console2.log("totalBorrowShares", bs);
        console2.log("bob shares left", _pos(bob).borrowShares);
        // Guard: (shares + 1e6) <= 1e7 * (assets + 1)  ->  with assets 0, shares must be <= 9e6
        console2.log("guard breached now?", (bs + 1e6) > 1e7 * (ba + 1) ? 1 : 0);
    }
}
