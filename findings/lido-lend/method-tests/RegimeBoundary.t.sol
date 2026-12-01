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

/// @notice Regime boundary: commit (mint shares) while the debt book is empty so the shares price at 0,
///         then execute (asset-borrow) once the book is non-empty. Does the controller's capacity check
///         (which uses the REQUESTED assets) miss the re-priced stranded shares?
contract RegimeBoundary is LiveStack {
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

    /// @dev Strand the maximum shares the guard allows at assets == 0, then asset-borrow up to capacity.
    function test_RB_strandThenAssetBorrow() public {
        vm.startPrank(bob);
        (, uint256 sh) = core.borrow(mp, 0, 12e24, bob, bob);
        core.repay(mp, 0, sh - 1, bob, "");
        vm.stopPrank();
        (,, uint256 ba0, uint256 bs0,) = _mkt();
        console2.log("stranded: assets", ba0);
        console2.log("stranded: shares", bs0);

        // Asset-borrow: the controller checks debt(=ceil(shares*(0+1)/(1+1e6)) = 0) + assets <= cap.
        // The core then recomputes debt from total shares. Measure.
        uint256 cap = _cap();
        vm.startPrank(bob);
        try core.borrow(mp, cap, 0, bob, bob) {
            console2.log("asset-borrow == cap succeeded");
        } catch {
            console2.log("asset-borrow == cap reverted");
        }
        vm.stopPrank();
        (,, uint256 ba1, uint256 bs1,) = _mkt();
        uint256 debtUp = uint256(_pos(bob).borrowShares).toAssetsUp(ba1, bs1);
        console2.log("after: totalBorrowAssets", ba1);
        console2.log("after: totalBorrowShares", bs1);
        console2.log("bob debt (up)         ", debtUp);
        console2.log("controller capacity   ", cap);
        console2.log("overshoot wei         ", debtUp > cap ? debtUp - cap : 0);
        assertLe(debtUp, cap + 2);
    }

    /// @dev Same, but strand shares FIRST across two borrowers so the re-price hits a victim's position.
    function test_RB_crossBorrowerReprice() public {
        // bob strands shares at assets==0
        vm.startPrank(bob);
        (, uint256 sh) = core.borrow(mp, 0, 12e24, bob, bob);
        core.repay(mp, 0, sh - 1, bob, "");
        vm.stopPrank();
        // carol is a separate borrower who strands more
        address carol = makeAddr("carol");
        _giveWstEth(carol, 12e18);
        vm.startPrank(carol);
        IERC20(WSTETH).approve(CORE, type(uint256).max);
        core.supplyCollateral(mp, 10e18, carol, "");
        vm.stopPrank();
        CollateralActivationConfig memory c = _cfg();
        vm.warp(block.timestamp + c.maxActivationDelay + c.maxGuardiansQuorumDelay + 1);
        vm.startPrank(carol);
        try core.borrow(mp, 0, 5e24, carol, carol) {
            console2.log("carol share-borrow at assets==0 succeeded");
        } catch {
            console2.log("carol share-borrow at assets==0 reverted");
        }
        vm.stopPrank();
        (,, uint256 ba, uint256 bs,) = _mkt();
        console2.log("total assets", ba);
        console2.log("total shares", bs);
    }
}
