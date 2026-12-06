// SPDX-License-Identifier: GPL-2.0-or-later
pragma solidity 0.8.36;

import {LiveStack} from "./LiveStack.sol";
import {console2} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Id} from "@lido-lend/src/interfaces/IMorpho.sol";
import {IExitBook} from "../../src/interfaces/IExitBook.sol";
import {IMorphoExitBook} from "../../src/interfaces/IMorphoExitBook.sol";
import {IRiskStewardDashboard} from "../../src/interfaces/IRiskStewardDashboard.sol";
import {PriorityRamp} from "../../src/types/ExitBookTypes.sol";
import {CollateralActivationConfig} from "../../src/types/CollateralActivationTypes.sol";
import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";

/// @notice Tests deployed MorphoExitBook full lifecycle (including 25% serviceFee), RiskStewardDashboard T24
///         cross-field tightening bounds, and LidoLend.liquidate E15/E16 seize-all on solvent unhealthy position.
contract MorphoBookAndSteward is LiveStack {
    address internal constant MORPHO_BOOK = 0xAd28EFa8f2ef56a68b0Eb6836f4aE1d2D6459Ecd;
    address internal constant STEWARD_DASH = 0xC3C241bC213EF3ba16234A7c689999209cE515D7;
    address internal constant EVMS = 0xFE5986E06210aC1eCC1aDCafc0cc7f8D63B3F977;
    address internal constant DAO_AGENT = 0x3e40D73EB977Dc6a537aF587D48316feE66E9C8c;
    address internal constant STEWARD_SAFE = 0x1011E8a0668da8bbED925cB5A6DA5aa128C2BB5E;

    function setUp() public {
        _live();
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

    /// @dev MorphoExitBook full lifecycle: allowlist, 25% service fee, partial fills, ramp, revoke auth, disallow, pause.
    function test_morphoExitBook_fullLifecycle_with25pctServiceFee() public {
        IMorphoExitBook book = IMorphoExitBook(MORPHO_BOOK);
        // Modeled governance acts: allowlist market, grant FEE_MANAGER_ROLE to DAO_AGENT, set 25% serviceFee.
        vm.prank(EVMS);
        book.setMarketAllowed(mp, true);
        bytes32 feeRole = keccak256("FEE_MANAGER_ROLE");
        vm.prank(DAO_AGENT);
        IAccessControl(MORPHO_BOOK).grantRole(feeRole, DAO_AGENT);
        vm.prank(DAO_AGENT);
        book.setServiceFee(DAO_AGENT, 0.25e18);

        // Alice supplies 100 WETH directly to core; authorizes MorphoExitBook.
        _giveWeth(alice, 100e18);
        vm.startPrank(alice);
        IERC20(WETH).approve(CORE, type(uint256).max);
        core.supply(mp, 100e18, 0, alice, "");
        core.setAuthorization(MORPHO_BOOK, true);

        // Place 80 WETH exit request: minFill 20 WETH, ramp 2% -> 10% over 1 day, deadline +2 days.
        PriorityRamp memory ramp = PriorityRamp({startRate: 0.02e18, endRate: 0.10e18, rampStart: 0, rampEnd: 1 days});
        uint256 id = book.placeExitRequest(Id.wrap(MARKET_ID), 80e18, alice, 20e18, 0, ramp, block.timestamp + 2 days);
        vm.stopPrank();

        // Fill below minFill must revert.
        vm.prank(mallory);
        vm.expectRevert();
        IExitBook(MORPHO_BOOK).fillExitRequest(id, 10e18, mallory);

        // Partial fill 20 WETH at t=0 (2% priority fee -> 0.4 WETH total: 0.1 WETH serviceCut, 0.3 WETH fillerReward).
        uint256 a0 = IERC20(WETH).balanceOf(alice);
        uint256 m0 = IERC20(WETH).balanceOf(mallory);
        uint256 f0 = IERC20(WETH).balanceOf(DAO_AGENT);
        vm.prank(mallory);
        IExitBook(MORPHO_BOOK).fillExitRequest(id, 20e18, mallory);

        assertEq(IERC20(WETH).balanceOf(alice) - a0, 19.6e18, "receiver 98%");
        assertEq(IERC20(WETH).balanceOf(mallory) - m0, 0.3e18, "filler 75% of 2%");
        assertEq(IERC20(WETH).balanceOf(DAO_AGENT) - f0, 0.1e18, "service fee 25% of 2%");
        assertEq(IERC20(WETH).balanceOf(MORPHO_BOOK), 0, "book holds 0 residual");

        // Disallowing market still allows filling existing open request; new requests revert.
        vm.prank(EVMS);
        book.setMarketAllowed(mp, false);
        vm.prank(alice);
        vm.expectRevert();
        book.placeExitRequest(Id.wrap(MARKET_ID), 10e18, alice, 0, 0, ramp, block.timestamp + 2 days);

        // Warp to midpoint of ramp (12h -> 6% priority fee): fill 30 WETH.
        vm.warp(block.timestamp + 12 hours);
        a0 = IERC20(WETH).balanceOf(alice);
        m0 = IERC20(WETH).balanceOf(mallory);
        f0 = IERC20(WETH).balanceOf(DAO_AGENT);
        vm.prank(mallory);
        IExitBook(MORPHO_BOOK).fillExitRequest(id, 30e18, mallory);
        assertEq(IERC20(WETH).balanceOf(alice) - a0, 28.2e18, "receiver 94%");
        assertEq(IERC20(WETH).balanceOf(mallory) - m0, 1.35e18, "filler 75% of 6%");
        assertEq(IERC20(WETH).balanceOf(DAO_AGENT) - f0, 0.45e18, "service fee 25% of 6%");

        // Revoking Morpho authorization blocks fills cleanly.
        vm.prank(alice);
        core.setAuthorization(MORPHO_BOOK, false);
        vm.prank(mallory);
        vm.expectRevert();
        IExitBook(MORPHO_BOOK).fillExitRequest(id, 30e18, mallory);
        vm.prank(alice);
        core.setAuthorization(MORPHO_BOOK, true);

        // Pausing blocks fills, leaves cancel live!
        vm.prank(STEWARD_SAFE);
        IExitBook(MORPHO_BOOK).pause();
        vm.prank(mallory);
        vm.expectRevert();
        IExitBook(MORPHO_BOOK).fillExitRequest(id, 30e18, mallory);
        vm.prank(alice);
        IExitBook(MORPHO_BOOK).cancelExitRequest(id);
        assertEq(uint256(IExitBook(MORPHO_BOOK).getExitRequest(id).status), 3, "Cancelled status");
    }

    /// @dev T24: RiskStewardDashboard cross-field bounds cannot be violated by market steward.
    function test_steward_T24_crossFieldBounds() public {
        IRiskStewardDashboard dash = IRiskStewardDashboard(STEWARD_DASH);
        Id id = Id.wrap(MARKET_ID);
        CollateralActivationConfig memory c = _cfg();

        // Attempt min > max -> reverts InvalidActivationDelays.
        vm.prank(STEWARD_SAFE);
        vm.expectRevert();
        dash.increaseActivationDelays(id, c.maxActivationDelay + 1, c.maxActivationDelay, c.maxGuardiansQuorumDelay);

        // Attempt max == maxGuardiansQuorumDelay (no quorum window) -> reverts InvalidMaxGuardiansQuorumDelay.
        vm.prank(STEWARD_SAFE);
        vm.expectRevert();
        dash.increaseActivationDelays(id, c.minActivationDelay, c.maxGuardiansQuorumDelay, c.maxGuardiansQuorumDelay);

        // Attempt quorumDelay > 7 days -> reverts MaxGuardiansQuorumDelayExceeded.
        vm.prank(STEWARD_SAFE);
        vm.expectRevert();
        dash.increaseActivationDelays(id, c.minActivationDelay, c.maxActivationDelay, uint40(7 days + 1));

        // Attempt minDepositAmount > minActivationAmount -> reverts InvalidMinDepositAmount.
        vm.prank(STEWARD_SAFE);
        vm.expectRevert();
        dash.increaseMinDepositAmount(id, c.minActivationAmount + 1);

        // Attempt activatingLockDuration > 7 days -> reverts MaxActivatingLockDurationExceeded.
        vm.prank(STEWARD_SAFE);
        vm.expectRevert();
        dash.increaseActivatingLockDuration(id, uint40(7 days + 1));

        // Attempt to loosen (lower) delay -> reverts NotTightened.
        vm.prank(STEWARD_SAFE);
        vm.expectRevert();
        dash.increaseActivationDelays(id, c.minActivationDelay - 1, c.maxActivationDelay, c.maxGuardiansQuorumDelay);

        // Valid tighten succeeds.
        vm.prank(STEWARD_SAFE);
        dash.increaseActivationDelays(id, c.minActivationDelay + 60, c.maxActivationDelay, c.maxGuardiansQuorumDelay);
        assertEq(_cfg().minActivationDelay, c.minActivationDelay + 60, "valid tighten succeeded");
    }

    /// @dev E15/E16: Liquidator CANNOT force bad-debt write-off on a solvent unhealthy position by seizing all collateral.
    function test_liquidate_E15_E16_seizeAllRejectedOnSolventUnhealthy() public {
        _giveWeth(alice, 200e18);
        vm.prank(alice);
        IERC20(WETH).approve(CORE, type(uint256).max);
        vm.prank(alice);
        core.supply(mp, 200e18, 0, alice, "");

        _giveWstEth(bob, 100e18);
        vm.prank(bob);
        IERC20(WSTETH).approve(CORE, type(uint256).max);
        vm.prank(bob);
        core.supplyCollateral(mp, 100e18, bob, "");
        _mature();

        uint256 cap = (100e18 * _price() / 1e36) * mp.lltv / 1e18;
        vm.prank(bob);
        core.borrow(mp, cap, 0, bob, bob);

        // Warp 30 days -> debt ~98.2% LTV (unhealthy since > 98% LLTV, but well below 99.4% = 1/LIF!).
        vm.warp(block.timestamp + 30 days);
        core.accrueInterest(mp);

        _giveWeth(mallory, 200e18);
        vm.prank(mallory);
        IERC20(WETH).approve(CORE, type(uint256).max);

        // Attempting seizeAssets = ALL 100 wstETH derives repaidShares > bob.borrowShares -> MUST revert!
        vm.prank(mallory);
        vm.expectRevert();
        core.liquidate(mp, bob, 100e18, 0, "");

        // Whereas repaying ALL bob.borrowShares succeeds, leaves bob with residual collateral and ZERO bad debt!
        uint256 bSh = _pos(bob).borrowShares;
        (uint256 saBefore,,,,) = _mkt();
        vm.prank(mallory);
        (uint256 seized,) = core.liquidate(mp, bob, 0, bSh, "");
        (uint256 saAfter,,,,) = _mkt();

        assertLt(seized, 100e18, "seized strictly < total collateral");
        assertGt(_pos(bob).collateral, 0, "bob keeps residual collateral");
        assertEq(_pos(bob).borrowShares, 0, "bob debt 0");
        assertEq(saAfter, saBefore, "zero bad debt socialized to lenders");
        console2.log("solvent unhealthy liq seized / bob residual wstETH", seized, _pos(bob).collateral);
    }
}
