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

/// @notice E3 measurement: borrow at exactly controller capacity -> instantly liquidatable?
contract E3Measure is LiveStack {
    using SharesMathLib for uint256;

    uint256 internal lltv;
    uint256 internal price;

    function setUp() public {
        _live();
        lltv = mp.lltv;
        (bool ok, bytes memory d) = ORACLE.staticcall(abi.encodeWithSignature("price()"));
        require(ok);
        price = abi.decode(d, (uint256));
        _giveWeth(alice, 1000e18);
        vm.startPrank(alice);
        IERC20(WETH).approve(CORE, 1000e18);
        core.supply(mp, 1000e18, 0, alice, "");
        vm.stopPrank();
        _giveWstEth(bob, 10e18);
        vm.startPrank(bob);
        IERC20(WSTETH).approve(CORE, type(uint256).max);
        core.supplyCollateral(mp, 10e18, bob, "");
        vm.stopPrank();
        CollateralActivationConfig memory c = _cfg();
        vm.warp(block.timestamp + c.maxActivationDelay + c.maxGuardiansQuorumDelay + 1);
    }

    function _cv(address who) internal view returns (uint256) {
        return Math.mulDiv(_pos(who).collateral, price, ORACLE_PRICE_SCALE);
    }

    function _cap(address who) internal view returns (uint256) {
        return Math.mulDiv(_cv(who), lltv, 1e18);
    }

    /// @dev Truth test: an actual liquidation attempt. Success => the position was liquidatable.
    function _liquidationSucceeds(address who) internal returns (bool) {
        _giveWeth(mallory, 1000e18);
        vm.startPrank(mallory);
        IERC20(WETH).approve(CORE, type(uint256).max);
        (bool ok,) = CORE.call(
            abi.encodeWithSignature(
                "liquidate((address,address,address,address,uint256),address,uint256,uint256,bytes)",
                mp, who, uint256(1), uint256(0), ""
            )
        );
        vm.stopPrank();
        return ok;
    }

    function test_E3_measure() public {
        // trigger a sync so the lot matures
        vm.prank(bob);
        core.accrueInterest(mp);
        uint256 cap = _cap(bob);
        console2.log("collateral        ", _pos(bob).collateral);
        console2.log("collateral value  ", _cv(bob));
        console2.log("capacity          ", cap);

        vm.startPrank(bob);
        IERC20(WETH).approve(CORE, type(uint256).max);
        core.borrow(mp, cap, 0, bob, bob);
        vm.stopPrank();

        (,, uint256 ba, uint256 bs,) = _mkt();
        uint256 debtShares = _pos(bob).borrowShares;
        uint256 debtUp = debtShares.toAssetsUp(ba, bs);
        uint256 debtDown = debtShares.toAssetsDown(ba, bs);
        console2.log("borrow shares     ", debtShares);
        console2.log("debt (up)         ", debtUp);
        console2.log("debt (down)       ", debtDown);
        console2.log("cap - debtDown    ", cap - debtDown);
        console2.log("liquidation of 1 wei collateral succeeds?", _liquidationSucceeds(bob) ? 1 : 0);

        // core: healthy iff debtUp <= mulDown(collateral, price) * lltv / 1e18
        uint256 coreLine = Math.mulDiv(Math.mulDiv(_pos(bob).collateral, price, 1e36), lltv, 1e18);
        console2.log("core line (floor) ", coreLine);
        console2.log("debtUp - coreLine", debtUp > coreLine ? debtUp - coreLine : 0);
    }
}
