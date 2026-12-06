// SPDX-License-Identifier: GPL-2.0-or-later
pragma solidity 0.8.36;

import {LiveStack} from "./LiveStack.sol";
import {console2} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IMorpho, Id, MarketParams} from "@lido-lend/src/interfaces/IMorpho.sol";
import {MarketParamsLib} from "@lido-lend/src/libraries/MarketParamsLib.sol";
import {ILidoLend} from "@lido-lend/src/interfaces/ILidoLend.sol";
import {ILidoLendERC4626} from "../../src/interfaces/ILidoLendERC4626.sol";
import {ILidoLendMarketController} from "../../src/interfaces/ILidoLendMarketController.sol";
import {CollateralActivationConfig} from "../../src/types/CollateralActivationTypes.sol";

/// @notice Reentrancy attacker probing all five LidoLend callbacks against Core, Controller, and Vault.
contract CallbackProber {
    using MarketParamsLib for MarketParams;
    ILidoLend public immutable core;
    ILidoLendERC4626 public immutable vault;
    MarketParams public mp;

    enum Mode {
        None,
        SupplyThenWithdraw,
        SupplyThenBorrow,
        SupplyCollatThenBorrow,
        SupplyCollatThenWithdrawCollat,
        RepayThenWithdraw,
        LiquidateThenFallbackExit,
        FlashLoanSupplyOverCap
    }

    Mode public mode;
    address public targetBorrower;
    uint256 public param;
    bool public innerSucceeded;
    bytes public innerErr;

    constructor(address _core, address _vault, MarketParams memory _mp) {
        core = ILidoLend(_core);
        vault = ILidoLendERC4626(_vault);
        mp = _mp;
        IERC20(_mp.loanToken).approve(_core, type(uint256).max);
        IERC20(_mp.collateralToken).approve(_core, type(uint256).max);
        IERC20(_mp.loanToken).approve(_vault, type(uint256).max);
    }

    function setMode(Mode m, address b, uint256 p) external {
        mode = m;
        targetBorrower = b;
        param = p;
        innerSucceeded = false;
        innerErr = "";
    }

    function runSupply(uint256 assets) external {
        core.supply(mp, assets, 0, address(this), hex"01");
    }

    function runSupplyCollateral(uint256 assets) external {
        core.supplyCollateral(mp, assets, address(this), hex"01");
    }

    function runRepay(uint256 shares, address onBehalf) external {
        core.repay(mp, 0, shares, onBehalf, hex"01");
    }

    function runLiquidate(address borrower, uint256 seizedAssets) external {
        core.liquidate(mp, borrower, seizedAssets, 0, hex"01");
    }

    function runFlashLoan(address token, uint256 assets) external {
        core.flashLoan(token, assets, hex"01");
    }

    function onMorphoSupply(uint256, bytes calldata) external {
        if (mode == Mode.SupplyThenWithdraw) {
            uint256 sh = core.position(mp.id(), address(this)).supplyShares;
            try core.withdraw(mp, 0, sh, address(this), address(this)) {
                innerSucceeded = true;
            } catch (bytes memory e) {
                innerErr = e;
            }
        }
    }

    function onMorphoSupplyCollateral(uint256 assets, bytes calldata) external {
        if (mode == Mode.SupplyCollatThenBorrow) {
            try core.borrow(mp, param, 0, address(this), address(this)) {
                innerSucceeded = true;
            } catch (bytes memory e) {
                innerErr = e;
            }
        } else if (mode == Mode.SupplyCollatThenWithdrawCollat) {
            try core.withdrawCollateral(mp, assets, address(this), address(this)) {
                innerSucceeded = true;
            } catch (bytes memory e) {
                innerErr = e;
            }
        }
    }

    function onMorphoRepay(uint256, bytes calldata) external {
        if (mode == Mode.RepayThenWithdraw) {
            uint256 sh = core.position(mp.id(), address(this)).supplyShares;
            try core.withdraw(mp, 0, sh, address(this), address(this)) {
                innerSucceeded = true;
            } catch (bytes memory e) {
                innerErr = e;
            }
        }
    }

    function onMorphoLiquidate(uint256, bytes calldata) external {
        if (mode == Mode.LiquidateThenFallbackExit) {
            uint256 sh = IERC20(address(vault)).balanceOf(address(this));
            try vault.fallbackExit(sh, address(this), address(this), 50) {
                innerSucceeded = true;
            } catch (bytes memory e) {
                innerErr = e;
            }
        }
    }

    function onMorphoFlashLoan(uint256 assets, bytes calldata) external {
        if (mode == Mode.FlashLoanSupplyOverCap) {
            try core.supply(mp, assets, 0, address(this), "") {
                innerSucceeded = true;
            } catch (bytes memory e) {
                innerErr = e;
            }
        }
    }
}

contract CallbackReentrancy is LiveStack {
    CallbackProber internal prober;

    function setUp() public {
        _live();
        prober = new CallbackProber(CORE, VAULT, mp);
    }

    function _mature() internal {
        CollateralActivationConfig memory c = _cfg();
        vm.warp(block.timestamp + c.maxActivationDelay + c.maxGuardiansQuorumDelay + 1);
    }

    /// @dev Callback 1: onMorphoSupply withdraws unpaid liquidity -> net WETH delta = 0, no value created.
    function test_cb_supply_reentersWithdraw_zeroGain() public {
        _giveWeth(alice, 100e18);
        vm.prank(alice);
        IERC20(WETH).approve(CORE, type(uint256).max);
        vm.prank(alice);
        core.supply(mp, 100e18, 0, alice, "");

        uint256 coreWeth0 = IERC20(WETH).balanceOf(CORE);
        _giveWeth(address(prober), 10); // 10 wei cushion for supply/withdraw share rounding
        prober.setMode(CallbackProber.Mode.SupplyThenWithdraw, address(0), 0);
        // Prober pulls its freshly-credited supplyShares inside callback, outer supply pulls 50 WETH back.
        prober.runSupply(50e18);

        assertTrue(prober.innerSucceeded(), "withdraw inside onMorphoSupply");
        assertLe(IERC20(WETH).balanceOf(address(prober)), 10, "prober WETH gain must be <= 0");
        assertGe(IERC20(WETH).balanceOf(CORE), coreWeth0, "core WETH cannot drop");
        assertEq(_pos(address(prober)).supplyShares, 0, "prober supplyShares must be 0");
    }

    /// @dev Callback 2a: onMorphoSupplyCollateral CANNOT borrow against unpaid activating collateral.
    function test_cb_supplyCollateral_cannotBorrowUnpaid() public {
        _giveWeth(alice, 100e18);
        vm.prank(alice);
        IERC20(WETH).approve(CORE, type(uint256).max);
        vm.prank(alice);
        core.supply(mp, 100e18, 0, alice, "");

        _giveWstEth(address(prober), 20e18);
        prober.setMode(CallbackProber.Mode.SupplyCollatThenBorrow, address(0), 1e18);
        prober.runSupplyCollateral(20e18);

        assertFalse(prober.innerSucceeded(), "borrow during onMorphoSupplyCollateral must revert");
        assertEq(_pos(address(prober)).borrowShares, 0, "no debt created");
    }

    /// @dev Callback 2b: onMorphoSupplyCollateral -> withdrawCollateral using core's wstETH; inflow reversed & 0 gain.
    function test_cb_supplyCollateral_withdrawSelfLoop_reversesInflow() public {
        // Seed wstETH in core via bob.
        _giveWstEth(bob, 100e18);
        vm.prank(bob);
        IERC20(WSTETH).approve(CORE, type(uint256).max);
        vm.prank(bob);
        core.supplyCollateral(mp, 100e18, bob, "");
        _mature();

        uint256 inflowBefore = ctl.currentInflow();
        uint256 coreWst0 = IERC20(WSTETH).balanceOf(CORE);
        prober.setMode(CallbackProber.Mode.SupplyCollatThenWithdrawCollat, address(0), 0);
        // Prober has 0 wstETH! Withdraws core's wstETH in callback, outer supplyCollateral pulls it back.
        prober.runSupplyCollateral(50e18);

        assertTrue(prober.innerSucceeded(), "withdrawCollateral inside callback");
        assertEq(IERC20(WSTETH).balanceOf(address(prober)), 0, "prober wstETH gain must be 0");
        assertEq(IERC20(WSTETH).balanceOf(CORE), coreWst0, "core wstETH conserved");
        assertEq(ctl.currentInflow(), inflowBefore, "inflow reversed completely");
        assertEq(_pos(address(prober)).collateral, 0, "prober collateral 0");
    }

    /// @dev Callback 3: onMorphoRepay withdraws own supply using unpaid repay liquidity -> strict conservation.
    function test_cb_repay_reentersWithdraw_zeroGain() public {
        _giveWeth(alice, 100e18);
        vm.prank(alice);
        IERC20(WETH).approve(CORE, type(uint256).max);
        vm.prank(alice);
        core.supply(mp, 100e18, 0, alice, "");

        // Prober supplies 20 WETH & borrows 20 WETH against 30 wstETH.
        _giveWeth(address(prober), 20e18);
        vm.prank(address(prober));
        core.supply(mp, 20e18, 0, address(prober), "");
        _giveWstEth(address(prober), 30e18);
        vm.prank(address(prober));
        core.supplyCollateral(mp, 30e18, address(prober), "");
        _mature();
        vm.prank(address(prober));
        core.borrow(mp, 20e18, 0, address(prober), bob); // send borrowed WETH away so prober holds 0 WETH

        uint256 bShares = _pos(address(prober)).borrowShares;
        uint256 coreWeth0 = IERC20(WETH).balanceOf(CORE);
        _giveWeth(address(prober), 1e15); // small cushion for interest + repay rounding
        uint256 pWeth0 = IERC20(WETH).balanceOf(address(prober));
        prober.setMode(CallbackProber.Mode.RepayThenWithdraw, address(0), 0);
        prober.runRepay(bShares, address(prober));

        assertTrue(prober.innerSucceeded(), "withdraw during onMorphoRepay");
        assertEq(_pos(address(prober)).borrowShares, 0, "debt repaid");
        assertEq(
            IERC20(WETH).balanceOf(CORE) + IERC20(WETH).balanceOf(address(prober)),
            coreWeth0 + pWeth0,
            "WETH strictly conserved across core+prober"
        );
    }

    /// @dev Callback 4: onMorphoLiquidate calls vault.fallbackExit while repaidAssets unpaid -> strict conservation.
    function test_cb_liquidate_reentersVaultFallbackExit() public {
        // Alice + prober deposit into vault; bob borrows to near-cap, accrues into liquidation.
        _giveWeth(alice, 110e18);
        vm.prank(alice);
        IERC20(WETH).approve(VAULT, type(uint256).max);
        vm.prank(alice);
        vault.deposit(110e18, alice);

        _giveWeth(address(prober), 20e18);
        vm.prank(address(prober));
        vault.deposit(20e18, address(prober));

        _giveWstEth(bob, 100e18);
        vm.prank(bob);
        IERC20(WSTETH).approve(CORE, type(uint256).max);
        vm.prank(bob);
        core.supplyCollateral(mp, 100e18, bob, "");
        _mature();

        // Borrow right up to 98% capacity, then push utilization high and accrue into unhealthy.
        uint256 price = _price();
        uint256 maxB = (100e18 * price / 1e36) * mp.lltv / 1e18;
        vm.prank(bob);
        core.borrow(mp, maxB, 0, bob, bob);

        // High utilization -> warp 60 days so bob becomes unhealthy (not bad debt yet).
        vm.warp(block.timestamp + 60 days);
        core.accrueInterest(mp);

        uint256 coreWeth0 = IERC20(WETH).balanceOf(CORE);
        uint256 coreWst0 = IERC20(WSTETH).balanceOf(CORE);
        // Fund prober with enough WETH to cover the liquidation repay.
        _giveWeth(address(prober), 30e18);
        uint256 proberWethBefore = IERC20(WETH).balanceOf(address(prober));

        prober.setMode(CallbackProber.Mode.LiquidateThenFallbackExit, bob, 0);
        prober.runLiquidate(bob, 10e18);

        // Fails closed! Because core reduced totalBorrowAssets before transferFrom(repaidAssets),
        // fallbackExit's liquid leg attempts to transfer WETH core doesn't physically hold yet -> reverts safely.
        assertFalse(prober.innerSucceeded(), "fallbackExit inside onMorphoLiquidate fails closed on unpaid WETH");
        assertLe(vault.managedSupplyShares(), _pos(VAULT).supplyShares, "vault managed <= actual");
        // Verify global token conservation (core + prober).
        assertEq(
            IERC20(WETH).balanceOf(CORE) + IERC20(WETH).balanceOf(address(prober)),
            coreWeth0 + proberWethBefore,
            "WETH conserved across core+prober"
        );
        assertEq(
            IERC20(WSTETH).balanceOf(CORE) + IERC20(WSTETH).balanceOf(address(prober)),
            coreWst0,
            "wstETH conserved across core+prober"
        );
        console2.log("prober wstETH received (liq only; inner fallbackExit failed closed)", IERC20(WSTETH).balanceOf(address(prober)));
    }

    /// @dev Callback 5: flashLoan cannot bypass supplyCap.
    function test_cb_flashLoan_cannotBypassSupplyCap() public {
        uint256 cap = ctl.supplyCap();
        _giveWeth(alice, cap);
        vm.prank(alice);
        IERC20(WETH).approve(CORE, type(uint256).max);
        // Supply up to cap - 1 WETH.
        (uint256 sa,,,,) = _mkt();
        uint256 room = cap - sa;
        vm.prank(alice);
        core.supply(mp, room, 0, alice, "");

        prober.setMode(CallbackProber.Mode.FlashLoanSupplyOverCap, address(0), 0);
        prober.runFlashLoan(WETH, 1e18);
        assertFalse(prober.innerSucceeded(), "flashLoan supply over cap must revert");
    }

    function _price() internal view returns (uint256) {
        (bool ok, bytes memory d) = ORACLE.staticcall(abi.encodeWithSignature("price()"));
        require(ok);
        return abi.decode(d, (uint256));
    }
}
