// SPDX-License-Identifier: GPL-2.0-or-later
pragma solidity 0.8.36;

import {LiveStack} from "./LiveStack.sol";
import {console2} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC4626} from "@openzeppelin/contracts/interfaces/IERC4626.sol";
import {Id} from "@lido-lend/src/interfaces/IMorpho.sol";
import {CollateralActivationConfig} from "../../src/types/CollateralActivationTypes.sol";

/// @notice Tests live 10% protocol fee accounting, vault full-exit after bad debt (managedSupplyShares
///         underflow check), vault.settle() direct path, and mint/withdraw twins.
contract FeeAndVaultEdge is LiveStack {
    address internal constant DAO_AGENT = 0x3e40D73EB977Dc6a537aF587D48316feE66E9C8c;
    address internal carol;

    function setUp() public {
        _live();
        carol = makeAddr("carol");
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

    /// @dev Live market has 10% protocol fee -> DAO Agent accrues feeShares, cannot be stolen, can withdraw.
    function test_fee_live10pct_accrualAndClaim() public {
        uint256 liveFee = mc.market(Id.wrap(MARKET_ID)).fee;
        assertEq(liveFee, 0.1e18, "live fee should be 10%");
        assertEq(mc.feeRecipient(), DAO_AGENT, "feeRecipient should be DAO Agent");

        _giveWeth(alice, 200e18);
        vm.prank(alice);
        IERC20(WETH).approve(VAULT, type(uint256).max);
        vm.prank(alice);
        vault.deposit(200e18, alice);

        _giveWstEth(bob, 100e18);
        vm.prank(bob);
        IERC20(WSTETH).approve(CORE, type(uint256).max);
        vm.prank(bob);
        core.supplyCollateral(mp, 100e18, bob, "");
        _mature();

        vm.prank(bob);
        core.borrow(mp, 115e18, 0, bob, bob);

        uint256 feeShares0 = _pos(DAO_AGENT).supplyShares;
        vm.warp(block.timestamp + 90 days);
        core.accrueInterest(mp);

        uint256 feeShares1 = _pos(DAO_AGENT).supplyShares;
        assertGt(feeShares1, feeShares0, "protocol fee shares minted");
        console2.log("fee shares minted (90d, 10% fee)", feeShares1 - feeShares0);

        // Unauthorized actor cannot steal fee shares.
        vm.prank(mallory);
        vm.expectRevert();
        core.withdraw(mp, 0, feeShares1 - feeShares0, DAO_AGENT, mallory);

        // DAO Agent withdraws accrued fee cleanly.
        uint256 agentWeth0 = IERC20(WETH).balanceOf(DAO_AGENT);
        vm.prank(DAO_AGENT);
        (uint256 feeAssets,) = core.withdraw(mp, 0, feeShares1 - feeShares0, DAO_AGENT, DAO_AGENT);
        assertEq(IERC20(WETH).balanceOf(DAO_AGENT) - agentWeth0, feeAssets, "fee claimed exact");
        assertGt(feeAssets, 0, "nonzero fee WETH claimed");
        console2.log("protocol fee WETH claimed", feeAssets);
    }

    /// @dev Full vault redemption after bad debt write-off (10% fee live): verify _managedSupplyShares never underflows.
    function test_vault_fullRedeemAfterBadDebt_noManagedUnderflow() public {
        // Alice and carol both deposit into vault (sole major liquidity).
        _giveWeth(alice, 100e18);
        vm.prank(alice);
        IERC20(WETH).approve(VAULT, type(uint256).max);
        vm.prank(alice);
        vault.deposit(100e18, alice);

        _giveWeth(carol, 29e18);
        vm.prank(carol);
        IERC20(WETH).approve(VAULT, type(uint256).max);
        vm.prank(carol);
        vault.deposit(29e18, carol);

        // Bob posts 100 wstETH and borrows to capacity (~122.5 WETH -> ~95% util).
        _giveWstEth(bob, 100e18);
        vm.prank(bob);
        IERC20(WSTETH).approve(CORE, type(uint256).max);
        vm.prank(bob);
        core.supplyCollateral(mp, 100e18, bob, "");
        _mature();

        uint256 cap = (100e18 * _price() / 1e36) * mp.lltv / 1e18;
        vm.prank(bob);
        core.borrow(mp, cap, 0, bob, bob);

        // Warp 180 days so debt exceeds 100% of collateral value -> bad debt branch triggers on seize-all.
        vm.warp(block.timestamp + 180 days);
        core.accrueInterest(mp);

        _giveWeth(mallory, 200e18);
        vm.prank(mallory);
        IERC20(WETH).approve(CORE, type(uint256).max);
        vm.prank(mallory);
        core.liquidate(mp, bob, 100e18, 0, "");

        // Verify bad debt was written off and borrow totals hit 0.
        (uint256 sa, uint256 ss, uint256 ba, uint256 bs,) = _mkt();
        assertEq(ba, 0, "borrowAssets 0");
        assertEq(bs, 0, "borrowShares 0");
        console2.log("post-bad-debt vault totalAssets", vault.totalAssets());
        console2.log("post-bad-debt vault totalSupply", vault.totalSupply());

        // Both vault depositors redeem 100% of their shares — neither may revert or underflow _managedSupplyShares!
        uint256 aSh = vault.balanceOf(alice);
        vm.prank(alice);
        uint256 aOut = vault.redeem(aSh, alice, alice);
        assertLe(vault.managedSupplyShares(), _pos(VAULT).supplyShares, "managed <= actual after alice");

        uint256 cSh = vault.balanceOf(carol);
        vm.prank(carol);
        uint256 cOut = vault.redeem(cSh, carol, carol);
        assertLe(vault.managedSupplyShares(), _pos(VAULT).supplyShares, "managed <= actual after carol");

        console2.log("alice redeemed after bad debt", aOut);
        console2.log("carol redeemed after bad debt", cOut);
        assertGt(aOut, 90e18, "alice recovered pro-rata");
        assertGt(cOut, 25e18, "carol recovered pro-rata");
        // Verify DAO Agent can also still withdraw its accrued fee shares cleanly.
        uint256 agentSh = _pos(DAO_AGENT).supplyShares;
        if (agentSh > 0) {
            vm.prank(DAO_AGENT);
            core.withdraw(mp, 0, agentSh, DAO_AGENT, DAO_AGENT);
        }
        (sa, ss,,,) = _mkt();
        assertGe(sa, 0);
        assertGe(ss, 0);
    }

    /// @dev Vault mint/withdraw twins + direct vault.settle() across 2 opted-in borrowers.
    function test_vault_directSettle_and_mintWithdrawTwins() public {
        // Test mint() and withdraw() twins first.
        _giveWeth(alice, 200e18);
        vm.prank(alice);
        IERC20(WETH).approve(VAULT, type(uint256).max);
        vm.prank(alice);
        uint256 mintedAssets = vault.mint(50e18, alice);
        assertGe(mintedAssets, 50e18 - 1e15, "minted assets ~50 WETH");

        vm.prank(alice);
        uint256 burnedForW = vault.withdraw(10e18, alice, alice);
        assertGt(burnedForW, 0, "withdraw burned shares");
        assertLe(vault.managedSupplyShares(), _pos(VAULT).supplyShares, "managed <= actual after mint/withdraw");

        // Deposit remaining 100 WETH so borrowers can borrow.
        vm.prank(alice);
        vault.deposit(100e18, alice);

        // Two borrowers (bob and carol) post collateral, borrow, and opt into personal settlement LTV = 50%.
        _giveWstEth(bob, 40e18);
        vm.prank(bob);
        IERC20(WSTETH).approve(CORE, type(uint256).max);
        vm.prank(bob);
        core.supplyCollateral(mp, 40e18, bob, "");

        _giveWstEth(carol, 40e18);
        vm.prank(carol);
        IERC20(WSTETH).approve(CORE, type(uint256).max);
        vm.prank(carol);
        core.supplyCollateral(mp, 40e18, carol, "");
        _mature();

        vm.prank(bob);
        core.borrow(mp, 40e18, 0, bob, bob);
        vm.prank(carol);
        core.borrow(mp, 40e18, 0, carol, carol);

        vm.prank(bob);
        ctl.setSettlementLtv(0.5e18);
        vm.prank(carol);
        ctl.setSettlementLtv(0.5e18);

        // Direct vault.settle() across both borrowers!
        address[] memory list = new address[](2);
        list[0] = bob;
        list[1] = carol;

        uint256 aSh0 = vault.balanceOf(alice);
        uint256 m0 = vault.managedSupplyShares();
        vm.prank(alice);
        (uint256 burned, uint256 seized, uint256 canceled) = vault.settle(aSh0, list, alice, alice);
        assertGt(burned, 0, "vault.settle burned shares");
        assertLt(burned, aSh0, "partial settle burned pro-rata only");
        assertGt(seized, 0, "seized collateral");
        assertGt(canceled, 0, "canceled debt");
        assertLt(vault.managedSupplyShares(), m0, "managed shares reduced");
        assertLe(vault.managedSupplyShares(), _pos(VAULT).supplyShares, "managed <= actual");

        // Running settle again with no remaining personal slice must revert NothingSettled.
        uint256 aSh1 = vault.balanceOf(alice);
        vm.prank(alice);
        vm.expectRevert();
        vault.settle(aSh1, list, alice, alice);

        console2.log("vault.settle burned / seized / canceled", burned, seized, canceled);
    }
}
