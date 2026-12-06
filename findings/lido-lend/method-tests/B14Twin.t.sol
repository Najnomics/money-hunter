// SPDX-License-Identifier: GPL-2.0-or-later
pragma solidity 0.8.36;

import {LiveStack} from "./LiveStack.sol";
import {console2} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {CollateralActivationConfig} from "../../src/types/CollateralActivationTypes.sol";
import {Position} from "@lido-lend/src/interfaces/IMorpho.sol";
import {SharesMathLib} from "@lido-lend/src/libraries/SharesMathLib.sol";

/// @notice B14 twin (settle leg) + P22: with unmanaged core credits present, can the vault's
///         managed-share accounting underflow (bricking every exit) or leak the unmanaged gift?
contract B14Twin is LiveStack {
    using SharesMathLib for uint256;

    address internal carol;

    function setUp() public {
        _live();
        carol = makeAddr("carol");
        _giveWeth(alice, 2000e18);
        vm.startPrank(alice);
        IERC20(WETH).approve(CORE, 2000e18);
        IERC20(WETH).approve(VAULT, type(uint256).max);
        core.supply(mp, 1000e18, 0, alice, ""); // core liquidity so vault deposits don't hit cap
        vm.stopPrank();
    }

    function _managed() internal view returns (uint256) {
        (bool ok, bytes memory d) = VAULT.staticcall(abi.encodeWithSignature("managedSupplyShares()"));
        require(ok);
        return abi.decode(d, (uint256));
    }

    function _actual() internal view returns (uint256) {
        return _pos(VAULT).supplyShares;
    }

    /// @dev The twin: vault redeems ALL of alice (burns managed shares). The invariant must hold before/after.
    function test_B14_redeemAll_keepsInvariant() public {
        // unmanaged gift first
        _giveWeth(mallory, 100e18);
        vm.startPrank(mallory);
        IERC20(WETH).approve(CORE, 100e18);
        core.supply(mp, 100e18, 0, VAULT, "");
        vm.stopPrank();

        vm.startPrank(alice);
        vault.deposit(100e18, alice);
        vm.stopPrank();
        uint256 m0 = _managed();
        uint256 a0 = _actual();
        console2.log("before: managed", m0);
        console2.log("before: actual ", a0);

        vm.startPrank(alice);
        vault.redeem(vault.balanceOf(alice), alice, alice);
        vm.stopPrank();
        console2.log("after : managed", _managed());
        console2.log("after : actual ", _actual());
        assertTrue(_managed() <= _actual(), "invariant broken by redeem");
        // The unmanaged gift must remain, not leaked to alice
        assertTrue(_actual() >= a0 - m0, "actual fell below the unmanaged remainder");
    }

    /// @dev Settle-leg twin: mallory opts in personally, alice exits via targeted settle. Managed accounting
    ///      decreases by consumed supply shares. With unmanaged credits, check invariant + no leak.
    function test_B14_settleLeg_keepsInvariant() public {
        _giveWeth(mallory, 100e18);
        vm.startPrank(mallory);
        IERC20(WETH).approve(CORE, 100e18);
        core.supply(mp, 100e18, 0, VAULT, "");
        vm.stopPrank();

        vm.startPrank(alice);
        vault.deposit(100e18, alice);
        vm.stopPrank();

        // borrower dave opts in to personal settlement at 50% LTV
        _giveWstEth(bob, 20e18);
        vm.startPrank(bob);
        IERC20(WSTETH).approve(CORE, type(uint256).max);
        IERC20(WETH).approve(CORE, type(uint256).max);
        core.supplyCollateral(mp, 20e18, bob, "");
        vm.stopPrank();
        CollateralActivationConfig memory c = _cfg();
        vm.warp(block.timestamp + c.maxActivationDelay + c.maxGuardiansQuorumDelay + 1);
        vm.startPrank(bob);
        core.borrow(mp, 20e18, 0, bob, bob);
        ctl.setSettlementLtv(0.5e18);
        vm.stopPrank();

        uint256 m0 = _managed();
        uint256 a0 = _actual();
        uint256 vs0 = vault.balanceOf(alice);
        address[] memory list = new address[](1);
        list[0] = bob;
        vm.startPrank(alice);
        (uint256 burned,,) = vault.settle(vs0, list, alice, alice);
        vm.stopPrank();
        console2.log("managed before", m0);
        console2.log("managed after ", _managed());
        console2.log("actual  before", a0);
        console2.log("actual  after ", _actual());
        console2.log("vault shares burned", burned);
        assertTrue(_managed() <= _actual(), "invariant broken by settle");
    }
}
