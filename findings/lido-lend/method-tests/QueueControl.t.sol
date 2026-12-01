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
import {MarketParamsLib} from "@lido-lend/src/libraries/MarketParamsLib.sol";

/// @notice P8/T12 — who controls the queue root? Anyone, via permissionless supplyCollateral(onBehalf).
///         Question: can an attacker move an INSOLVENT borrower off the heap root so the bad-debt gate
///         (root-only check) passes while a different borrower is insolvent, then settle into them?
contract QueueControl is LiveStack {
    using SharesMathLib for uint256;

    address internal carol; // solvent borrower
    address internal dave; // will become insolvent
    uint256 internal price;

    function setUp() public {
        _live();
        carol = makeAddr("carol");
        dave = makeAddr("dave");
        (bool ok, bytes memory d) = ORACLE.staticcall(abi.encodeWithSignature("price()"));
        price = abi.decode(d, (uint256));

        _giveWeth(alice, 5000e18);
        vm.startPrank(alice);
        IERC20(WETH).approve(CORE, 1000e18);
        core.supply(mp, 1000e18, 0, alice, "");
        vm.stopPrank();
    }

    function _postAndBorrow(address who, uint256 wst, uint256 borrowWeth) internal {
        _giveWstEth(who, wst);
        vm.startPrank(who);
        IERC20(WSTETH).approve(CORE, type(uint256).max);
        IERC20(WETH).approve(CORE, type(uint256).max);
        core.supplyCollateral(mp, wst, who, "");
        vm.stopPrank();
        CollateralActivationConfig memory c = _cfg();
        vm.warp(block.timestamp + c.maxActivationDelay + c.maxGuardiansQuorumDelay + 1);
        vm.startPrank(who);
        core.borrow(mp, borrowWeth, 0, who, who);
        vm.stopPrank();
    }

    function _root() internal view returns (address) {
        (bool ok, bytes memory d) = CONTROLLER.staticcall(abi.encodeWithSignature("nextSettlementBorrower(uint256)", uint256(0)));
        require(ok);
        (address r,) = abi.decode(d, (address, bytes32));
        return r;
    }

    function _hasBadDebt() internal view returns (bool) {
        (bool ok, bytes memory d) = CONTROLLER.staticcall(abi.encodeWithSignature("hasBadDebt()"));
        require(ok);
        return abi.decode(d, (bool));
    }

    function test_T12_reorderRoot() public {
        // carol: 10 wstETH, small borrow -> low LTV
        _postAndBorrow(carol, 10e18, 1e18);
        // dave: 10 wstETH, max-ish borrow -> high LTV (near liquidation)
        _postAndBorrow(dave, 10e18, 12.2e18);

        console2.log("root", _root());
        console2.log("root is dave?", _root() == dave ? 1 : 0);

        // Anyone: donate collateral to CAROL so her key drops... that does not move dave.
        // Real move: make dave NOT the max by raising someone above him. Can't raise dave's debt.
        // Alternative: push dave's key DOWN by donating collateral to dave (attacker-funded).
        uint256 daveKeyBefore = _key(dave);
        console2.log("dave key before", daveKeyBefore);
        _giveWstEth(mallory, 100e18);
        vm.startPrank(mallory);
        IERC20(WSTETH).approve(CORE, type(uint256).max);
        core.supplyCollateral(mp, 100e18, dave, ""); // permissionless, on behalf of dave
        vm.stopPrank();
        uint256 daveKeyAfter = _key(dave);
        console2.log("dave key after ", daveKeyAfter);
        console2.log("root now carol?", _root() == carol ? 1 : 0);

        // Dave's donated collateral is INACTIVE (freshly supplied). His LTV for borrowing capacity is
        // now terrible, but his queue key (which uses RAW collateral) dropped. So:
        //  - controller bad-debt gate looks at raw collateral -> dave looks solvent
        //  - dave's ACTIVE collateral is unchanged -> he cannot borrow more (good)
        // but what does settlement do? Personal/root policy use raw collateral too.
        console2.log("hasBadDebt after donation?", _hasBadDebt() ? 1 : 0);
        console2.log("dave collateral", _pos(dave).collateral);
        assertTrue(true);
    }

    function _key(address who) internal view returns (uint256) {
        uint256 n = ctl.settlementBorrowersCount();
        for (uint256 i; i < n; ++i) {
            (address[] memory b, uint256[] memory k) = ctl.settlementBorrowers(i, 1);
            if (b[0] == who) return k[0];
        }
        return 0;
    }
}
