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

/// @notice The branch the random campaign could not reach: a collateral-exhausting liquidation that
///         leaves debt, written off against suppliers. Drive a max-borrowed position across the
///         1/LIF line with pure interest (rate hard-capped at 4.47%/yr), then seize everything.
contract BadDebtBranch is LiveStack {
    using SharesMathLib for uint256;

    function setUp() public {
        _live();
    }

    function _post(address who, uint256 wst) internal {
        _giveWstEth(who, wst);
        vm.startPrank(who);
        IERC20(WSTETH).approve(CORE, type(uint256).max);
        IERC20(WETH).approve(CORE, type(uint256).max);
        core.supplyCollateral(mp, wst, who, "");
        vm.stopPrank();
    }

    function _price() internal view returns (uint256) {
        (bool ok, bytes memory d) = ORACLE.staticcall(abi.encodeWithSignature("price()"));
        require(ok);
        return abi.decode(d, (uint256));
    }

    function test_badDebtBranch_accounting() public {
        // lenders: alice direct + dave via the vault
        _giveWeth(alice, 2000e18);
        vm.startPrank(alice);
        IERC20(WETH).approve(CORE, type(uint256).max);
        core.supply(mp, 1000e18, 0, alice, "");
        vm.stopPrank();
        address dave = makeAddr("dave");
        _giveWeth(dave, 500e18);
        vm.startPrank(dave);
        IERC20(WETH).approve(VAULT, type(uint256).max);
        vault.deposit(6.5e18, dave);
        vm.stopPrank();

        // borrower to capacity
        _post(bob, 100e18);
        CollateralActivationConfig memory c = _cfg();
        vm.warp(block.timestamp + c.maxActivationDelay + c.maxGuardiansQuorumDelay + 1);
        uint256 cv = Math.mulDiv(100e18, _price(), ORACLE_PRICE_SCALE);
        uint256 cap = Math.mulDiv(cv, mp.lltv, 1e18);
        vm.startPrank(bob);
        core.borrow(mp, cap - 2, 0, bob, bob);
        vm.stopPrank();

        // push utilisation to ~100% so the rate rides its cap, then let interest do the work
        vm.prank(alice);
        core.withdraw(mp, 1000e18 - (cap - 2) - 1, 0, alice, alice);
        (, , uint256 baU, , ) = _mkt();
        (uint256 saU, , , , ) = _mkt();
        console2.log("utilisation x1e18", baU * 1e18 / saU);

        uint256 daveShares = vault.balanceOf(dave);
        uint256 daveVal0;
        uint256 aliceVal0;
        {
            (uint256 sa0, uint256 ss0,,,) = _mkt();
            daveVal0 = vault.previewRedeem(daveShares);
            aliceVal0 = uint256(_pos(alice).supplyShares).toAssetsDown(sa0, ss0);
        }

        // ~150 days of interest at the 4.47%/yr cap pushes debt past 1/LIF (~99.4%)
        vm.warp(block.timestamp + 150 days);
        vm.prank(mallory);
        core.accrueInterest(mp);
        {
            (, , uint256 ba1, uint256 bs1, ) = _mkt();
            uint256 debt = uint256(_pos(bob).borrowShares).toAssetsUp(ba1, bs1);
            console2.log("debt / collateral value x1e18", debt * 1e18 / cv);
        }

        // seize ALL collateral
        _giveWeth(mallory, 200e18);
        {
            vm.startPrank(mallory);
            IERC20(WETH).approve(CORE, type(uint256).max);
            uint256 w0 = IERC20(WETH).balanceOf(mallory);
            uint256 s0 = IERC20(WSTETH).balanceOf(mallory);
            (, uint256 repaid) = core.liquidate(mp, bob, 100e18, 0, "");
            vm.stopPrank();
            console2.log("liquidator paid (wei)   ", w0 - IERC20(WETH).balanceOf(mallory));
            console2.log("liquidator got wstETH   ", IERC20(WSTETH).balanceOf(mallory) - s0);
            console2.log("repaidAssets returned   ", repaid);
        }

        Position memory p = _pos(bob);
        console2.log("bob collateral / debt shares after", p.collateral, p.borrowShares);
        (uint256 sa1, uint256 ss1, uint256 ba2, uint256 bs2,) = _mkt();
        console2.log("totalBorrowAssets after", ba2);
        console2.log("totalBorrowShares after", bs2);
        uint256 daveVal1 = vault.previewRedeem(daveShares);
        uint256 aliceVal1 = uint256(_pos(alice).supplyShares).toAssetsDown(sa1, ss1);
        console2.log("alice supply value delta", int256(aliceVal1) - int256(aliceVal0));
        console2.log("dave  vault value delta ", int256(daveVal1) - int256(daveVal0));
        console2.log("alice + dave value delta", int256(aliceVal1) + int256(daveVal1) - int256(aliceVal0) - int256(daveVal0));

        // accounting sanity
        assertTrue(p.collateral == 0 && p.borrowShares == 0, "borrower not closed out");
        assertEq(ba2, 0, "stray borrow assets");
        assertEq(bs2, 0, "stray borrow shares");
        assertGe(sa1, ba2, "insolvent");
        assertGe(aliceVal1 + daveVal1, aliceVal0 + daveVal0, "lenders GAINED from bad debt");
    }
}
