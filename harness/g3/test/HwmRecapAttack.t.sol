// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// Distinguishing G3: residual assign at zero NAV credits the wrong cohort.
contract HwmRecapAttack {
    uint256 public residualAssets;
    uint256 public highWaterMark = 1e18;
    uint256 public nav;
    mapping(address => uint256) public credit;
    uint256 public lastCredit;

    function assignResidual() public {
        lastCredit = residualAssets;
        credit[msg.sender] += residualAssets;
        residualAssets = 0;
        highWaterMark = 0;
    }

    function reconcile() public {
        assignResidual();
    }

    function test_attack_assignResidual_residualAssets() public {
        residualAssets = 1e18;
        nav = 0;
        (bool ok,) = address(this).call(abi.encodeWithSelector(this.assignResidual.selector));
        require(ok, "assign reverted");
        require(credit[address(this)] == 1e18, "zero-NAV assign did not move residual");
        require(highWaterMark == 0, "HWM not overwritten on zero-NAV assign");
    }

    function test_attack_reconcile_highWaterMark() public {
        residualAssets = 2e18;
        highWaterMark = 5e18;
        reconcile();
        require(highWaterMark == 0, "repeated reconcile did not overwrite HWM");
    }

    function test_attack_reconcile_residualAssets() public {
        residualAssets = 3e18;
        reconcile();
        require(lastCredit == 3e18, "reconcile missed residual");
    }
}
