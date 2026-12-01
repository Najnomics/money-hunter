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

/// @notice Bucket-table checks: unmanaged core credits (B14), donated loan tokens (B15), and the
///         hedged round trip (deposit -> immediate withdraw must not grow any vault bucket).
contract Buckets is LiveStack {
    using SharesMathLib for uint256;

    function setUp() public {
        _live();
        _giveWeth(alice, 1000e18);
        _giveWstEth(bob, 20e18);
        // seed market liquidity
        vm.startPrank(alice);
        IERC20(WETH).approve(CORE, 1000e18);
        IERC20(WETH).approve(VAULT, 1000e18);
        core.supply(mp, 500e18, 0, alice, "");
        vm.stopPrank();
    }

    /// @dev P1/B14: anyone can call core.supply(onBehalf = vault) (permissionless). The vault excludes it
    ///      from totalAssets. Then a vault withdraw() pulls core liquidity: does the core withdraw consume
    ///      the UNMANAGED shares, leaving managed shares stranded? Does the price move?
    function test_B14_unmanagedCoreCredit() public {
        uint256 ta0 = vault.totalAssets();
        uint256 ts0 = vault.totalSupply();
        // mallory supplies 100 WETH directly to core on behalf of the vault
        _giveWeth(mallory, 100e18);
        vm.startPrank(mallory);
        IERC20(WETH).approve(CORE, 100e18);
        (, uint256 malloryShares) = core.supply(mp, 100e18, 0, VAULT, "");
        vm.stopPrank();
        uint256 ta1 = vault.totalAssets();
        console2.log("totalAssets before", ta0);
        console2.log("totalAssets after ", ta1);
        console2.log("price moved?", ta1 * 1e18 / ts0 != ta0 * 1e18 / ts0 ? 1 : 0);

        // Alice (a vault depositor) now exits via fallbackExit; core withdraw burns shares from the vault's
        // position. Which shares does core burn? Core is fungible: managed vs unmanaged indistinguishable.
        vm.startPrank(alice);
        vault.deposit(100e18, alice);
        vm.stopPrank();
        (uint256 ss,) = _vaultCoreShares();
        uint256 managed = _managed();
        console2.log("vault core supply shares", ss);
        console2.log("managed shares        ", managed);
        console2.log("unmanaged (stranded)  ", ss - managed);
        // Can a vault holder withdraw MORE than their managed backing because of mallory's gift?
        uint256 aw = vault.maxWithdraw(alice);
        console2.log("alice maxWithdraw", aw);
        assertTrue(aw <= 100e18 + 1, "unmanaged credit leaked into withdrawals");
    }

    /// @dev B15: loan tokens donated straight to the vault. Are they counted? Recoverable?
    function test_B15_donatedLoanTokens() public {
        uint256 ta0 = vault.totalAssets();
        _giveWeth(mallory, 50e18);
        vm.prank(mallory);
        IERC20(WETH).transfer(VAULT, 50e18);
        uint256 ta1 = vault.totalAssets();
        console2.log("totalAssets moved by direct token gift?", ta1 != ta0 ? 1 : 0);
        console2.log("vault WETH balance", IERC20(WETH).balanceOf(VAULT));
        assertTrue(ta1 == ta0, "donation moved the price");
    }

    /// @dev Hedged round trip: deposit then withdraw immediately. No bucket may grow.
    function test_hedgedRoundTrip_depositWithdraw() public {
        uint256 w0 = IERC20(WETH).balanceOf(alice);
        vm.startPrank(alice);
        IERC20(WETH).approve(VAULT, type(uint256).max);
        uint256 sh = vault.deposit(100e18, alice);
        vault.withdraw(vault.maxWithdraw(alice), alice, alice);
        vm.stopPrank();
        uint256 w1 = IERC20(WETH).balanceOf(alice);
        console2.log("alice weth delta (round trip)", uint256(int256(w1) - int256(w0)));
        console2.log("alice vault shares left", vault.balanceOf(alice));
    }

    function _vaultCoreShares() internal view returns (uint256, uint256) {
        Position memory p = _pos(VAULT);
        return (p.supplyShares, p.collateral);
    }

    function _managed() internal view returns (uint256) {
        (bool ok, bytes memory d) = VAULT.staticcall(abi.encodeWithSignature("managedSupplyShares()"));
        require(ok);
        return abi.decode(d, (uint256));
    }
}
