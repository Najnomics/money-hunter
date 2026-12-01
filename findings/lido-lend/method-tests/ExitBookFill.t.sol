// SPDX-License-Identifier: GPL-2.0-or-later
pragma solidity 0.8.36;

import {LiveStack} from "./LiveStack.sol";
import {console2} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC4626} from "@openzeppelin/contracts/interfaces/IERC4626.sol";
import {IExitBook} from "../../src/interfaces/IExitBook.sol";
import {IErc4626ExitBook} from "../../src/interfaces/IErc4626ExitBook.sol";
import {PriorityRamp} from "../../src/types/ExitBookTypes.sol";
import {CollateralActivationConfig} from "../../src/types/CollateralActivationTypes.sol";

/// @notice Exit-book fill path on the DEPLOYED Erc4626ExitBook. The book has not allowlisted the live
///         vault yet; this models that documented governance act by pranking the role holder
///         (EVMScriptExecutor holds ALLOWLIST_MANAGER_ROLE). Everything else is ordinary user flow.
contract ExitBookFill is LiveStack {
    address internal constant BOOK = 0x0d2580e4c9b20507eDFAeFC7777d760F12Ad55D4;
    address internal constant EVMS = 0xFE5986E06210aC1eCC1aDCafc0cc7f8D63B3F977;

    address internal dave; // honest filler

    function setUp() public {
        _live();
        dave = makeAddr("dave");
    }

    function _post(address who, uint256 wst) internal {
        _giveWstEth(who, wst);
        vm.prank(who);
        IERC20(WSTETH).approve(CORE, type(uint256).max);
        vm.prank(who);
        core.supplyCollateral(mp, wst, who, "");
    }

    function _mature() internal {
        CollateralActivationConfig memory c = _cfg();
        vm.warp(block.timestamp + c.maxActivationDelay + c.maxGuardiansQuorumDelay + 1);
    }

    function _ramp(uint256 s, uint256 e) internal pure returns (PriorityRamp memory) {
        return PriorityRamp({startRate: s, endRate: e, rampStart: 0, rampEnd: 1 days});
    }

    /// @dev Governance act (modeled): allowlist the live vault for new requests.
    function _allowlist() internal {
        vm.prank(EVMS);
        IErc4626ExitBook(BOOK).setVaultAllowed(IERC4626(VAULT), true);
    }

    function test_eb_happyPath_fill_numbers() public {
        _allowlist();
        // alice: vault lender. bob: borrower drains liquidity.
        _giveWeth(alice, 100e18);
        vm.prank(alice);
        IERC20(WETH).approve(VAULT, type(uint256).max);
        vm.prank(alice);
        vault.deposit(100e18, alice);
        _post(bob, 100e18);
        _mature();
        vm.prank(bob);
        IERC20(WETH).approve(CORE, type(uint256).max);
        vm.prank(bob);
        core.borrow(mp, 95e18, 0, bob, bob);

        uint256 aShares = vault.balanceOf(alice);
        vm.prank(alice);
        IERC20(VAULT).approve(BOOK, type(uint256).max);
        vm.prank(alice);
        uint256 id = IErc4626ExitBook(BOOK).placeExitRequest(IERC4626(VAULT), 50e18, alice, 0, 0, _ramp(0.01e18, 0.10e18), block.timestamp + 2 days);
        console2.log("request id", id);

        // Filler prepares liquidity, then fills in its own transaction.
        _giveWeth(dave, 50e18);
        vm.prank(dave);
        IERC20(WETH).approve(VAULT, type(uint256).max);
        vm.prank(dave);
        vault.deposit(50e18, dave);
        uint256 d0 = IERC20(WETH).balanceOf(dave);
        uint256 a0 = IERC20(WETH).balanceOf(alice);
        vm.prank(dave);
        IExitBook(BOOK).fillExitRequest(id, 50e18, dave);
        console2.log("alice received (wei)", IERC20(WETH).balanceOf(alice) - a0);
        console2.log("filler reward (wei)  ", IERC20(WETH).balanceOf(dave) - d0);
        console2.log("alice vault shares burned", aShares - vault.balanceOf(alice));
        // Filler's residual position: liquid part + illiquid part.
        console2.log("filler vault shares held", vault.balanceOf(dave));
        console2.log("filler maxWithdraw      ", vault.maxWithdraw(dave));
    }

    /// @dev L-17 fix re-test: per-fill share-burn limit with 1-wei fills (documented n-1 excess).
    function test_eb_L17_shareBurnLimit_manyTinyFills() public {
        _allowlist();
        _giveWeth(alice, 100e18);
        vm.prank(alice);
        IERC20(WETH).approve(VAULT, type(uint256).max);
        vm.prank(alice);
        vault.deposit(100e18, alice);
        uint256 quote = vault.previewWithdraw(1000); // requiredShares for 1000 wei
        vm.prank(alice);
        IERC20(VAULT).approve(BOOK, type(uint256).max);
        vm.prank(alice);
        uint256 id = IErc4626ExitBook(BOOK).placeExitRequest(
            IERC4626(VAULT), 1000, alice, 1, quote /* maxShareBurn = exact placement quote */, _ramp(0, 0), block.timestamp + 2 days
        );
        uint256 before = vault.balanceOf(alice);
        uint256 n = 1000;
        for (uint256 i; i < n; ++i) {
            vm.prank(alice);
            IExitBook(BOOK).fillExitRequest(id, 1, alice); // self-fill at 0 fee: isolates the burn
        }
        uint256 burned = before - vault.balanceOf(alice);
        console2.log("placement quote (shares)", quote);
        console2.log("owner set maxShareBurn   ", quote);
        console2.log("shares actually burned   ", burned);
        console2.log("excess over owner limit  ", burned - quote);
    }
}
