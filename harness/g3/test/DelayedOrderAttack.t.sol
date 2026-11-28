// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// Distinguishing G3: after the price print, commit/window/free balance stay optional.
contract DelayedOrderAttack {
    uint256 public executionWindow;
    uint256 public minDelay;
    uint256 public freeBalance;
    uint256 public commitTime;
    bool public binding = true;

    function commit(uint256 window) public {
        executionWindow = window; // no minimum delay
        commitTime = block.timestamp;
        minDelay = 1;
        binding = true;
    }

    function addMargin(uint256 amount) public {
        if (amount == 0) {
            freeBalance = 0;
            binding = false;
        } else {
            freeBalance += amount;
        }
    }

    function stretchWindow(uint256 extra) public {
        executionWindow += extra;
        binding = false;
    }

    function test_attack_commit_executionWindow() public {
        commit(1);
        stretchWindow(1 days);
        require(!binding, "window stretch kept the order binding");
        require(executionWindow > 1, "executionWindow not a free option");
    }

    function test_attack_withdraw_freeBalance() public {
        freeBalance = 1e18;
        commit(60);
        addMargin(0);
        require(!binding, "post-print withdraw did not void the committed order");
        require(freeBalance == 0, "freeBalance still funds the fill");
    }

    function test_attack_execute_freeBalance() public {
        test_attack_withdraw_freeBalance();
    }
}
