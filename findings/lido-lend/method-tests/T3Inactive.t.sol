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

/// @notice T3: asset-borrow vs share-borrow with INACTIVE collateral present.
///         Controller: debt + requestedAssets <= floor(ACTIVE * price * lltv).
///         Core (post-write): recomputedDebt <= floor(FULL * price) * lltv.
///         With inactive collateral the core check is the looser one. Measure the overshoot of
///         recomputed debt over controller capacity across share-price regimes.
contract T3Inactive is LiveStack {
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
    }

    function _maxBorrow(uint256 activeWst, uint256 inactiveWst) internal returns (uint256 maxOk, uint256 debtAfter, uint256 cap) {
        // Phase 1: post `activeWst`, let it mature. Bob also holds a WETH cushion for repay rounding.
        _giveWstEth(bob, activeWst + inactiveWst + 1e18);
        _giveWeth(bob, 10e18);
        vm.startPrank(bob);
        IERC20(WSTETH).approve(CORE, type(uint256).max);
        IERC20(WETH).approve(CORE, type(uint256).max);
        core.supplyCollateral(mp, activeWst, bob, "");
        vm.stopPrank();
        CollateralActivationConfig memory c = _cfg();
        vm.warp(block.timestamp + c.maxActivationDelay + c.maxGuardiansQuorumDelay + 1);
        vm.prank(bob);
        core.accrueInterest(mp); // trigger sync -> matures

        // Phase 2: post `inactiveWst` (stays inactive; fresh lot).
        vm.startPrank(bob);
        core.supplyCollateral(mp, inactiveWst, bob, "");
        vm.stopPrank();

        uint256 active = activeWst;
        cap = Math.mulDiv(Math.mulDiv(active, price, ORACLE_PRICE_SCALE), mp.lltv, 1e18);

        // Binary search largest asset-borrow that succeeds. Each probe: borrow then repay-all
        // (repay-all is permissionless for onBehalf and returns debt to exactly zero shares).
        uint256 lo;
        uint256 hi = cap * 2;
        while (lo < hi) {
            uint256 mid = (lo + hi + 1) / 2;
            bool ok;
            vm.startPrank(bob);
            try core.borrow(mp, mid, 0, bob, bob) {
                ok = true;
            } catch {
                ok = false;
            }
            vm.stopPrank();
            if (ok) {
                lo = mid;
                vm.startPrank(bob);
                core.repay(mp, 0, _pos(bob).borrowShares, bob, "");
                vm.stopPrank();
            } else {
                if (mid == 0) break;
                hi = mid - 1;
            }
        }
        maxOk = lo;

        vm.startPrank(bob);
        core.borrow(mp, maxOk, 0, bob, bob);
        vm.stopPrank();
        (,, uint256 ba, uint256 bs,) = _mkt();
        debtAfter = uint256(_pos(bob).borrowShares).toAssetsUp(ba, bs);
    }

    function test_T3_inactive_smallInactive() public {
        (uint256 maxOk, uint256 debt, uint256 cap) = _maxBorrow(10e18, 10e18);
        console2.log("cap            ", cap);
        console2.log("max asset borrow", maxOk);
        console2.log("debt after (up) ", debt);
        console2.log("overshoot wei   ", debt > cap ? debt - cap : 0);
        assertLe(debt, cap + 2, "overshoot beyond rounding");
    }

    function test_T3_inactive_hugeInactive_highSharePrice() public {
        // tiny active, huge inactive: share price of DEBT is driven by market totals, not this position.
        (uint256 maxOk, uint256 debt, uint256 cap) = _maxBorrow(10e18, 500e18);
        console2.log("cap            ", cap);
        console2.log("max asset borrow", maxOk);
        console2.log("debt after (up) ", debt);
        console2.log("overshoot wei   ", debt > cap ? debt - cap : 0);
    }
}
