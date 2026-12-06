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
import {SettlementSlice} from "../../src/types/SettlementTypes.sol";

/// @notice T7/P5/P7 (outcome-based): after a forced seizure that eats ACTIVE collateral, does the
///         surviving ACTIVATING lot keep its timer and remain withdrawable per the promises?
///         Promise: "A surviving activating remainder keeps its existing start and base delay".
contract SeizeTwin is LiveStack {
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

    function _canWithdraw(address who, uint256 amt) internal returns (bool) {
        vm.startPrank(who);
        (bool ok,) = CORE.call(
            abi.encodeWithSignature(
                "withdrawCollateral((address,address,address,address,uint256),uint256,address,address)",
                mp, amt, who, who
            )
        );
        vm.stopPrank();
        return ok;
    }

    function test_T7_seizeActiveThenBorrowerExit() public {
        _post(bob, 10e18);
        _mature();
        // borrow against the matured 10
        vm.startPrank(bob);
        core.borrow(mp, 10e18, 0, bob, bob);
        vm.stopPrank();
        // fresh activating lot of 10 (inactive, timer running)
        _post(bob, 10e18);
        uint256 t0 = block.timestamp;

        // A settle seizes ~4 wstETH worth. Promise: active is consumed FIRST; activating survives with its timer.
        (,, uint256 ba, uint256 bs,) = _mkt();
        uint256 debtWei = uint256(_pos(bob).borrowShares).toAssetsUp(ba, bs);
        uint256 cutShares = uint256(_pos(bob).borrowShares) / 2; // ~5 WETH of debt
        vm.startPrank(alice);
        // root policy: bob is the root; alice's settleable supply is large
        try core.settle(mp, cutShares, alice, bob, alice) {
            console2.log("settle succeeded");
        } catch {
            console2.log("settle reverted (policy)");
        }
        vm.stopPrank();
        console2.log("bob collateral after seize", _pos(bob).collateral);
        console2.log("bob debt shares        ", _pos(bob).borrowShares);

        // Can bob withdraw any ACTIVE remainder right now (lock is 0 in live config)?
        bool w1 = _canWithdraw(bob, 1e18);
        console2.log("bob can withdraw 1 wstETH now?", w1 ? 1 : 0);

        // Right after: can he withdraw the whole inactive (all-or-nothing)? That's allowed only covering all.
        bool wAll = _canWithdraw(bob, _pos(bob).collateral);
        console2.log("bob can withdraw ALL now?", wAll ? 1 : 0);
    }

    /// @dev Edge: after the seize above, keep cutting bob until his collateral is exhausted through
    ///         settlement. Does the activating lot release correctly, and can bob still exit?
    function test_T7_repeatedSettleThenExit() public {
        _post(bob, 10e18);
        _mature();
        vm.startPrank(bob);
        core.borrow(mp, 10e18, 0, bob, bob);
        vm.stopPrank();
        _post(bob, 10e18);

        // use the typed interface directly
        for (uint256 i; i < 6; ++i) {
            (address root, SettlementSlice memory slice) = ctl.nextSettlementBorrower(0);
            if (root == address(0) || slice.borrowShares == 0) break;
            vm.startPrank(alice);
            try core.settle(mp, slice.borrowShares, alice, root, alice) {
                console2.log("settle", i);
            } catch {
                console2.log("settle reverted at", i);
                break;
            }
            vm.stopPrank();
        }
        console2.log("bob collateral", _pos(bob).collateral);
        console2.log("bob debt shares", _pos(bob).borrowShares);
        // Now can bob exit?
        bool wAll = _canWithdraw(bob, _pos(bob).collateral);
        console2.log("bob can withdraw ALL?", wAll ? 1 : 0);
    }
}
