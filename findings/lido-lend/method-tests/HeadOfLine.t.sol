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

/// @notice Head-of-line attack on fallbackExit (P23 / T12): a quote the controller returns but the
///         core/controller rejects on execution reverts the WHOLE fallbackExit, including the liquid leg.
///         Can an attacker install such a root and block every vault lender's exit?
contract HeadOfLine is LiveStack {
    using SharesMathLib for uint256;

    uint256 internal price;
    address internal carol; // honest borrower
    address internal dave; // vault lender (victim)

    function setUp() public {
        _live();
        carol = makeAddr("carol");
        dave = makeAddr("dave");
        (bool ok, bytes memory d) = ORACLE.staticcall(abi.encodeWithSignature("price()"));
        price = abi.decode(d, (uint256));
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

    /// @dev Dave deposits into the vault; carol borrows most of it. Then mallory tries to become a
    ///      blocking root. Measure whether dave's fallbackExit still works.
    function test_HOL_fallbackExitSurvivesAttackerRoot() public {
        _giveWeth(dave, 100e18);
        vm.startPrank(dave);
        IERC20(WETH).approve(VAULT, type(uint256).max);
        vault.deposit(100e18, dave);
        vm.stopPrank();

        _post(carol, 50e18);
        _mature();
        vm.startPrank(carol);
        core.borrow(mp, 60e18, 0, carol, carol); // 60% utilization
        vm.stopPrank();

        // Mallory: a borrower with tiny debt, tries to be root with a slice that reverts on execute.
        // Highest key = highest debt/collateral. Mallory posts small collateral and borrows max.
        _post(mallory, 10e18);
        _mature();
        vm.startPrank(mallory);
        try core.borrow(mp, 12e18, 0, mallory, mallory) {
            console2.log("mallory borrowed max (key ~0.98)");
        } catch {
            console2.log("mallory borrow failed");
        }
        vm.stopPrank();

        (address root,) = ctl.nextSettlementBorrower(0);
        console2.log("root is mallory?", root == mallory ? 1 : 0);
        console2.log("hasBadDebt", ctl.hasBadDebt() ? 1 : 0);

        // Dave exits via fallbackExit
        vm.startPrank(dave);
        IERC20(address(vault)).approve(VAULT, type(uint256).max);
        try vault.fallbackExit(vault.balanceOf(dave), dave, dave, 0) returns (uint256 burned, uint256 loan, uint256 coll, uint256 debt) {
            console2.log("dave fallbackExit OK; burned", burned);
            console2.log("  loan assets", loan);
            console2.log("  collateral ", coll);
            console2.log("  debt canceled", debt);
        } catch {
            console2.log("dave fallbackExit REVERTED");
        }
        vm.stopPrank();
    }
}
