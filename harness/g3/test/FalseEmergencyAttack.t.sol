// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// Distinguishing G3: close/renounce latches emergency mode while cash is intact.
contract FalseEmergencyAttack {
    bool public emergencyMode;
    uint256 public cash = 1e18;
    uint256 public size = 1e18;

    function close() public {
        size = 0;
        if (cash > 0) {
            emergencyMode = true; // false latch: solvency intact
        }
    }

    function renounceOwnership() public {
        emergencyMode = true;
    }

    function open() public view {
        require(!emergencyMode, "false emergency blocks open");
    }

    function test_attack_close_emergencyMode() public {
        require(cash > 0, "fixture insolvent");
        close();
        require(emergencyMode, "close did not false-latch");
        require(cash > 0, "cash was not intact");
    }

    function test_attack_renounceOwnership_emergencyMode() public {
        renounceOwnership();
        require(emergencyMode, "renounce did not latch");
        require(cash > 0, "cash was not intact");
    }

    function test_attack_open_emergencyMode() public {
        emergencyMode = true;
        (bool ok,) = address(this).call(abi.encodeWithSelector(this.open.selector));
        require(!ok, "open still admitted under false emergency");
    }
}
